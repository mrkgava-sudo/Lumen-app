//
//  GravityTweak.swift
//  Lumen — Gravity Lite (порт Cyanide, AGPL-3.0; оригинал — Gravity by Julio Verne)
//
//  Всё через RemoteCall в SpringBoard: физика иконок на домашнем экране.
//  Стоп возвращает позиции иконок, респринг возвращает сток.
//

import Foundation
import Combine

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
    @Published var busy = false
    @Published var status = ""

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
        isActive = false
        status = ""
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
                completion(ok)
            }
        }
    }

    func stop(completion: @escaping (Bool) -> Void = { _ in }) {
        let mgr = laramgr.shared
        guard mgr.rcready else {
            isActive = false
            completion(false)
            return
        }
        busy = true
        status = "Останавливаю…"
        LumenRuntime.runSpringBoard(mgr, name: "Lumen Gravity Stop") {
            ch_gravity_stop()
        } completion: { ok in
            DispatchQueue.main.async {
                self.busy = false
                self.isActive = !ok
                self.status = ok ? "Иконки на месте" : "Стоп не прошёл — смотри журнал"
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
