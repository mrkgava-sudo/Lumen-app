//
//  LumenRuntime.swift
//  Lumen — исполнитель операций RemoteCall в SpringBoard
//
//  Адаптировано из CyanideHomeRuntime (Cyanide, AGPL-3.0, kolbicz/Cyanide):
//  одна последовательная очередь для всех операций SpringBoard, удержание
//  гейта операции на всё время работы, проверка поколения жизненного цикла.
//

import Foundation

private func lumenCHLogTrampoline(_ msg: UnsafePointer<CChar>?) {
    guard let msg else { return }
    let line = String(cString: msg)
    DispatchQueue.main.async {
        laramgr.shared.logmsg(line)
    }
}

enum LumenRuntime {
    private static var didBootstrap = false
    private static let springBoardQueue = DispatchQueue(label: "com.lumen.springboard-ops", qos: .userInitiated)

    static func bootstrap() {
        if didBootstrap { return }
        didBootstrap = true
        ch_set_log_callback(lumenCHLogTrampoline)
    }

    /// Запускает работу в SpringBoard через RemoteCall.
    static func runSpringBoard(_ mgr: laramgr, name: String,
                               work: @escaping () -> Bool,
                               completion: @escaping (Bool) -> Void) {
        bootstrap()
        guard mgr.rcready, !mgr.appInBackground, !mgr.lifecycleTeardownInFlight,
              !mgr.backgroundSuspendInFlight, let proc = mgr.sbProc else {
            mgr.logmsg("(lumen) \(name): RemoteCall не готов")
            completion(false)
            return
        }
        if proc.isBroken {
            let reason = proc.lastError ?? "сессия RemoteCall сломана; нужен респринг"
            mgr.rcLastError = reason
            mgr.logmsg("(lumen) \(name) blocked: \(reason)")
            completion(false)
            return
        }
        let generation = mgr.lifecycleGeneration
        mgr.logmsg("(lumen) \(name)...")
        springBoardQueue.async {
            guard mgr.lifecycleGeneration == generation, !proc.isBroken else {
                DispatchQueue.main.async {
                    mgr.logmsg("(lumen) \(name) -> пропущено (сессия устарела)")
                    completion(false)
                }
                return
            }
            guard ch_remote_begin_operation() else {
                DispatchQueue.main.async {
                    mgr.logmsg("(lumen) \(name) -> пропущено (сессия закрывается)")
                    completion(false)
                }
                return
            }
            defer { ch_remote_end_operation() }
            ch_remote_set_session(proc)
            let workOK = work()
            let broken = proc.isBroken
            let err = broken ? proc.lastError : nil
            let ok = workOK && !broken
            DispatchQueue.main.async {
                let stale = mgr.lifecycleGeneration != generation
                if stale {
                    mgr.logmsg("(lumen) \(name) -> устарело")
                    completion(false)
                } else {
                    mgr.rcLastError = (err?.isEmpty == false) ? err : nil
                    mgr.logmsg("(lumen) \(name) -> \(ok ? "ок" : "ошибка")")
                    completion(ok)
                }
            }
        }
    }

    private static let tiltLock = NSLock()
    private static var tiltPending = false

    /// Тихий вызов: обновление угла и силы гравитации в SpringBoard (наклон телефона).
    /// Один вызов в полёте — очередь не копится и SpringBoard не лагает.
    static func tiltGravity(_ angle: Double, _ magnitude: Double) {
        let mgr = laramgr.shared
        guard mgr.rcready, !mgr.lifecycleTeardownInFlight, let proc = mgr.sbProc, !proc.isBroken else { return }
        tiltLock.lock()
        if tiltPending {
            tiltLock.unlock()
            return
        }
        tiltPending = true
        tiltLock.unlock()
        springBoardQueue.async {
            defer {
                tiltLock.lock()
                tiltPending = false
                tiltLock.unlock()
            }
            guard !proc.isBroken, ch_remote_begin_operation() else { return }
            defer { ch_remote_end_operation() }
            ch_remote_set_session(proc)
            _ = ch_gravity_update_angle(angle, magnitude)
        }
    }
}
