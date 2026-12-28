//
//  GravityTweak.swift
//  Lumen — Gravity Lite (порт Cyanide, AGPL-3.0; оригинал — Gravity by Julio Verne)
//
//  Всё через RemoteCall в SpringBoard: физика иконок на домашнем экране.
//  Стоп возвращает позиции иконок, респринг возвращает сток.
//

import Foundation
import Combine
import CoreMotion
import QuartzCore

struct GravityParams: Codable, Equatable {
    var includeDock = false
    var allowsRotation = true
    var magnitude = 1.0
    var bounce = 0.25
    var friction = 0.1
    var resistance = 0.0
    var angularResistance = 0.0
    var explosionForce = 0.5
}

final class GravityTweak: ObservableObject {
    static let shared = GravityTweak()

    private let paramsKey = "lumen_gravity_params"

    @Published var params: GravityParams {
        didSet { persist() }
    }
    @Published var isActive = false
    @Published var armed = false
    @Published var busy = false
    @Published var status = ""

    private let motion = CMMotionManager()
    private let motionQueue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInitiated
        return q
    }()
    private var tiltRunning = false
    private var lastAngle = Double.pi / 2
    private var lastMag = 0.0
    private var lastSent: CFTimeInterval = 0
    private var baseMagnitude = 1.0
    private var shakeHits = 0
    private var lastShake: CFTimeInterval = 0
    private var bgRestoreItem: DispatchWorkItem?
    private var watchdogTimer: Timer?

    private init() {
        if let d = UserDefaults.standard.data(forKey: "lumen_gravity_params"),
           let p = try? JSONDecoder().decode(GravityParams.self, from: d) {
            params = p
        } else {
            params = GravityParams()
        }
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(params) {
            UserDefaults.standard.set(d, forKey: paramsKey)
        }
    }

    /// После респринга гравитации уже нет — сбрасываем только локальный флаг.
    func resetLocalState() {
        cancelBackgroundAutoRestore()
        stopWatchdog()
        stopTilt()
        stopKeepAlive()
        ch_gravity_forget()
        isActive = false
        armed = false
        status = ""
    }

    // MARK: - Наклон (гироскоп) и фон

    /// Гравитация следует наклону телефона: акселерометр -> угол/сила -> SpringBoard.
    private func startTilt() {
        guard motion.isAccelerometerAvailable else { return }
        baseMagnitude = params.magnitude
        tiltRunning = true
        lastAngle = Double.pi / 2
        lastMag = 0
        lastSent = 0
        motion.accelerometerUpdateInterval = 0.15
        shakeHits = 0
        motion.startAccelerometerUpdates(to: motionQueue) { [weak self] data, _ in
            guard let self, self.tiltRunning, let a = data?.acceleration else { return }

            // Встряска -> иконки возвращаются на место.
            let m = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            let now = CACurrentMediaTime()
            if m > 2.05 {
                self.shakeHits += 1
            } else {
                self.shakeHits = 0
            }
            if self.shakeHits >= 1 && now - self.lastShake > 1.6 {
                self.lastShake = now
                self.shakeHits = 0
                DispatchQueue.main.async { self.handleShake() }
                return
            }

            // Экран: x вправо, y вниз. Вектор «вниз» на экране = (a.x, -a.y).
            let sx = a.x
            let sy = -a.y
            let horiz = (sx * sx + sy * sy).squareRoot()
            guard horiz > 0.08 else { return }
            let angle = atan2(sy, sx)
            // Реже шлём в SpringBoard: только заметное изменение наклона,
            // и не чаще раза в секунду — иначе телефон начинает лагать.
            if abs(angle - self.lastAngle) < 0.06 && now - self.lastSent < 1.0 { return }
            self.lastAngle = angle
            self.lastSent = now
            LumenRuntime.tiltGravity(angle, -1.0)
        }
    }

    /// Встряхнул телефон — переключаем: иконки на место / снова гравитация.
    private func handleShake() {
        guard !busy else { return }
        if isActive {
            status = "Встряска — возвращаю иконки"
            stopInternal(keepWatching: true) { _ in }
        } else if armed {
            status = "Встряска — снова гравитация"
            resumeFromShake()
        }
    }

    /// Второе встряхивание: возвращаем гравитацию без повторного захвата
    /// (снапшоты и жесты уже на месте — только снова включаем физику).
    private func resumeFromShake() {
        let mgr = laramgr.shared
        guard mgr.rcready else {
            armed = true
            status = "Сессия пропала — нажми «Применить» заново"
            return
        }
        busy = true
        status = "Возвращаю гравитацию…"
        LumenRuntime.runSpringBoard(mgr, name: "Lumen Gravity Resume") {
            ch_gravity_resume()
        } completion: { ok in
            DispatchQueue.main.async {
                self.busy = false
                self.isActive = ok
                self.armed = !ok
                self.status = ok ? "Гравитация снова включена" : "Не получилось — нажми «Применить» заново"
                if ok { self.startWatchdog() }
            }
        }
    }

    // MARK: - Автовозврат в фоне и безопасный уход в фон

    /// Если гравитация осталась включённой в фоне, через 3 минуты вернуть иконки
    /// и штатно усыпить сессию (чтобы не держать RemoteCall в фоне вечно).
    func scheduleBackgroundAutoRestore() {
        cancelBackgroundAutoRestore()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.busy else { return }
            if self.isActive {
                self.status = "Автовозврат иконок"
                self.stop { _ in }
            } else if self.armed {
                self.armed = false
                self.stop { _ in }
            }
        }
        bgRestoreItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: item)
    }

    func cancelBackgroundAutoRestore() {
        bgRestoreItem?.cancel()
        bgRestoreItem = nil
    }

    /// После остановки: выключаем наклон и keep-alive; если приложение в фоне —
    /// штатно усыпляем сессию (RemoteCall снимается, carrier паркуется).
    private func finalizeStopped() {
        cancelBackgroundAutoRestore()
        stopWatchdog()
        stopTilt()
        stopKeepAlive()
        armed = false
        if UIApplication.shared.applicationState != .active {
            laramgr.shared.suspendForBackground {
                laramgr.shared.parkCarrierForBackground()
            }
        }
    }

    // MARK: - Защита от респринга во время использования

    /// Сторож: пока гравитация активна (или «на взводе»), раз в 3 с проверяем,
    /// что SpringBoard-сессия жива. Если SpringBoard перезапустился — сбрасываем
    /// состояние гравитации, чтобы не остаться с мёртвыми удалёнными указателями.
    private func startWatchdog() {
        stopWatchdog()
        let t = Timer(timeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.checkSpringBoardAlive()
        }
        watchdogTimer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
    }

    private func checkSpringBoardAlive() {
        guard isActive || armed else { return }
        let mgr = laramgr.shared
        if let proc = mgr.sbProc {
            let pid = proc.pid
            if proc.isBroken || (pid > 0 && kill(pid, 0) != 0 && errno == ESRCH) {
                mgr.logmsg("[lumen] SpringBoard перезапустился — гравитация сброшена")
                resetAfterSpringBoardLoss()
            }
        } else {
            mgr.logmsg("[lumen] сессия SpringBoard пропала — гравитация сброшена")
            resetAfterSpringBoardLoss()
        }
    }

    private func resetAfterSpringBoardLoss() {
        cancelBackgroundAutoRestore()
        stopWatchdog()
        stopTilt()
        stopKeepAlive()
        ch_gravity_forget()
        isActive = false
        armed = false
        status = "SpringBoard перезапустился — гравитация сброшена"
        if UIApplication.shared.applicationState != .active {
            laramgr.shared.suspendForBackground {
                laramgr.shared.parkCarrierForBackground()
            }
        }
    }

    private func stopTilt() {
        guard tiltRunning else { return }
        tiltRunning = false
        motion.stopAccelerometerUpdates()
    }

    /// Пока гравитация активна, приложение остаётся живым в фоне (тихий звук),
    /// чтобы RemoteCall мог обновлять наклон, пока пользователь на домашнем экране.
    private func startKeepAlive() {
        if !kaenabled { toggleka() }
    }

    private func stopKeepAlive() {
        if kaenabled { toggleka() }
    }

    func apply(completion: @escaping (Bool) -> Void = { _ in }) {
        let mgr = laramgr.shared
        guard mgr.rcready else {
            status = "Нужна сессия с RemoteCall"
            completion(false)
            return
        }
        let p = params
        busy = true
        status = "Запускаю гравитацию…"
        LumenRuntime.runSpringBoard(mgr, name: "Lumen Gravity") {
            ch_gravity_apply_ex(p.includeDock, p.allowsRotation, p.magnitude, p.bounce,
                                p.friction, p.resistance, p.angularResistance, p.explosionForce)
        } completion: { ok in
            DispatchQueue.main.async {
                self.busy = false
                self.isActive = ok
                self.status = ok ? "Гравитация включена" : "Не получилось — смотри журнал"
                if ok {
                    self.armed = false
                    self.startTilt()
                    self.startKeepAlive()
                    self.startWatchdog()
                }
                completion(ok)
            }
        }
    }

    func stop(completion: @escaping (Bool) -> Void = { _ in }) {
        stopInternal(keepWatching: false, completion: completion)
    }

    private func stopInternal(keepWatching: Bool, completion: @escaping (Bool) -> Void) {
        let mgr = laramgr.shared
        guard mgr.rcready else {
            isActive = false
            if keepWatching { armed = true } else { finalizeStopped() }
            completion(false)
            return
        }
        busy = true
        status = "Останавливаю…"
        LumenRuntime.runSpringBoard(mgr, name: keepWatching ? "Lumen Gravity Pause" : "Lumen Gravity Stop") {
            keepWatching ? ch_gravity_pause() : ch_gravity_stop()
        } completion: { ok in
            DispatchQueue.main.async {
                self.busy = false
                self.isActive = !ok
                if ok {
                    if keepWatching {
                        self.armed = true
                        self.status = "Иконки на месте — встряхни ещё раз для гравитации"
                    } else {
                        self.status = "Иконки на месте"
                        self.finalizeStopped()
                    }
                } else {
                    self.status = "Стоп не прошёл — смотри журнал"
                }
                completion(ok)
            }
        }
    }

    func explode(completion: @escaping (Bool) -> Void = { _ in }) {
        let mgr = laramgr.shared
        guard mgr.rcready, isActive else {
            completion(false)
            return
        }
        busy = true
        let force = params.explosionForce
        LumenRuntime.runSpringBoard(mgr, name: "Lumen Gravity Explosion") {
            ch_gravity_explosion(force)
        } completion: { ok in
            DispatchQueue.main.async {
                self.busy = false
                completion(ok)
            }
        }
    }
}
