//
//  LumenModel.swift
//  Lumen — оркестратор: поддержка, сессия, журнал, восстановление
//
//  Одна сессия эксплойта на запуск приложения:
//    mgr.run (ядро) → vfsinit (VFS) → sbxescape (SBX) → rcinit (SpringBoard).
//  Ничего не пишет в ядро до нажатия «Запустить».
//

import SwiftUI
import Combine
import UIKit

final class LumenModel: ObservableObject {
    static let shared = LumenModel()

    let mgr = laramgr.shared
    let profile = ProfileService.shared
    let journal = TweakJournal.shared
    let fonts = FontTweak.shared
    let gravity = GravityTweak.shared

    @Published var supported: Bool = false
    @Published var supportText: String = "проверка…"
    @Published var starting: Bool = false
    @Published var step: String = ""
    @Published var lastError: String = ""
    @Published var notice: String = ""
    @Published var autoResume: Bool = true

    private var everStarted = false

    // MARK: - Состояния для шапки

    var kernelState: String {
        if mgr.dsready { return "R/W" }
        return mgr.dsrunning ? "…" : "выкл"
    }

    var springBoardState: String {
        mgr.rcready ? "на связи" : "—"
    }

    var sessionActive: Bool {
        mgr.dsready && mgr.vfsready && mgr.sbxready && mgr.rcready
    }

    // MARK: - Проверка

    func bootstrap() {
        let ok = profile.check()
        if ok {
            let applied = profile.apply()
            mgr.profileReady = applied && lara_profile_ready()
            supported = applied
            supportText = applied ? "профиль ✓" : "профиль есть, но не применился"
        } else {
            supported = false
            supportText = profile.reason
        }
    }

    /// Автозапуск эксплойта сразу при открытии приложения (если поддерживается
    /// и сессии ещё нет) — не надо ждать нажатия «Запустить».
    func autoStartIfNeeded() {
        guard supported, !mgr.dsready, !mgr.dsrunning, !starting,
              !mgr.lifecycleTeardownInFlight, !mgr.backgroundSuspendInFlight else { return }
        start()
    }

    // MARK: - Сессия

    /// Кнопка «Запустить / Продолжить»: начинает с первого невыполненного шага.
    func startOrContinue() {
        guard supported, !starting, !sessionActive else { return }
        if !mgr.dsready {
            start()
            return
        }
        starting = true
        lastError = ""
        if !mgr.vfsready {
            runVFS()
        } else if !mgr.sbxready {
            runSBX()
        } else if !mgr.rcready {
            runRC()
        } else {
            starting = false
            afterSessionReady()
        }
    }

    func start() {
        guard supported, !starting, !mgr.dsrunning, !mgr.dsready else { return }
        starting = true
        lastError = ""
        notice = ""
        step = "Эксплойт: KASLR и ядро…"
        mgr.logmsg("[lumen] запуск сессии")

        mgr.run { [weak self] ok in
            DispatchQueue.main.async {
                guard let self else { return }
                guard ok else {
                    self.fail("Эксплойт не запустился — смотри журнал")
                    return
                }
                self.everStarted = true
                self.runVFS()
            }
        }
    }

    private func runVFS() {
        step = "VFS: доступ к системным файлам…"
        mgr.vfsinit { [weak self] vok in
            DispatchQueue.main.async {
                guard let self else { return }
                guard vok else {
                    self.fail("VFS init не прошёл")
                    return
                }
                self.runSBX()
            }
        }
    }

    private func runSBX() {
        step = "Sandbox escape…"
        mgr.sbxescape { [weak self] sok in
            DispatchQueue.main.async {
                guard let self else { return }
                guard sok else {
                    self.fail("Sandbox escape не прошёл")
                    return
                }
                self.runRC()
            }
        }
    }

    private func runRC() {
        step = "RemoteCall: SpringBoard…"
        mgr.rcinit(process: "SpringBoard", migbypass: false) { [weak self] rok in
            DispatchQueue.main.async {
                guard let self else { return }
                if rok {
                    self.starting = false
                    self.step = "Сессия активна"
                    self.afterSessionReady()
                } else {
                    self.fail("RemoteCall не поднялся")
                }
            }
        }
    }

    private func fail(_ text: String) {
        starting = false
        lastError = text
        step = "Ошибка"
        mgr.logmsg("[lumen] \(text)")
    }

    /// Сессия поднялась: проверяем SpringBoard, подтверждаем/откатываем транзакции шрифтов.
    private func afterSessionReady() {
        let pid = mgr.rccall(name: "getpid")
        if pid == 0 {
            mgr.logmsg("[lumen] внимание: SpringBoard не ответил на getpid")
        } else {
            mgr.logmsg("[lumen] SpringBoard на связи, pid=\(pid)")
        }

        for e in journal.pendingApplied {
            journal.confirm(target: e.target)
            mgr.logmsg("[lumen] транзакция подтверждена: \(URL(fileURLWithPath: e.target).lastPathComponent)")
        }

        let pending = journal.pendingWriting
        if !pending.isEmpty {
            var restored = 0
            for e in pending where fonts.restoreOriginal(targetPath: e.target) { restored += 1 }
            mgr.logmsg("[lumen] прерванная запись: восстановлено \(restored) из \(pending.count)")
            notice = "Прерванная запись шрифта: оригинал возвращён (\(restored)/\(pending.count))"
            emergencyRespring()
        }
    }

    // MARK: - Респринг и восстановление

    func emergencyRespring() {
        gravity.resetLocalState()
        step = "Респринг…"
        mgr.logmsg("[lumen] респринг")
        mgr.respring()
    }

    func restoreEverything() {
        guard mgr.vfsready || mgr.sbxready else {
            lastError = "Нужна сессия (VFS/SBX) — сначала «Запустить»"
            return
        }
        lastError = ""
        if gravity.isActive { gravity.stop() }
        let restored = fonts.restoreAll()
        mgr.logmsg("[lumen] вернуть всё: восстановлено \(restored.ok), ошибок \(restored.failed)")
        if restored.failed == 0 {
            notice = "Всё возвращено как было"
            emergencyRespring()
        } else {
            lastError = "Не всё вернулось (\(restored.failed)) — смотри журнал"
        }
    }

    // MARK: - Жизненный цикл

    /// Вызывается на переходе в active: поднять сессию, если она была и её нет.
    func onForeground() {
        mgr.handleSceneBecameActive()
        if supported && autoResume && everStarted && !mgr.dsready && !starting
            && !mgr.dsrunning && !mgr.lifecycleTeardownInFlight {
            start()
        }
    }
}
