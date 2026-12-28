//
//  ProfileService.swift
//  Lumen — поддержка устройства и выбор подписанного профиля
//
//  Диапазон поддержки — всё, что допускает Terminus: iOS 27.0–27.2.1,
//  от iPhone 11 до iPhone Duo (и iPad) — по подписанным профилям lara-f2.
//  Для основной пары iPhone15,2 / 24B119 вшит запасной профиль, чтобы
//  всё работало без сети.
//

import Foundation
import Combine

final class ProfileService: ObservableObject {
    static let shared = ProfileService()

    struct Device {
        let machine: String
        let osVersion: String
        let build: String
        let kernelVersion: String
    }

    /// Основная пара, для которой профиль лежит в приложении.
    static let bundledMachine = "iPhone15,2"
    static let bundledBuild = "24B119"
    static let bundledResource = "profile-iphone15.2-24b119.signed"

    @Published private(set) var supported: Bool = false
    @Published private(set) var reason: String = ""
    @Published private(set) var source: String = ""

    let device: Device

    private init() {
        device = ProfileService.readDevice()
    }

    // MARK: - Чтение данных устройства

    static func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size + 1)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
        return String(cString: buf)
    }

    static func readDevice() -> Device {
        let machine = sysctlString("hw.machine")
        let build = sysctlString("kern.osversion")
        let kernel = sysctlString("kern.version")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return Device(machine: machine, osVersion: "\(v.majorVersion).\(v.minorVersion)",
                      build: build, kernelVersion: kernel)
    }

    var deviceLine: String {
        "\(device.machine) · iOS \(device.osVersion) (\(device.build))"
    }

    var isBundledPair: Bool {
        device.machine == Self.bundledMachine && device.build == Self.bundledBuild
    }

    // MARK: - Вшитый запасной профиль

    /// Кладёт вшитый подписанный профиль в кеш, если его там нет.
    /// Кеш читает lara_profile_init()/lara_profile_supported() до сети.
    func installBundledFallbackIfNeeded() {
        guard isBundledPair else { return }
        guard let cachedPtr = lara_profile_cached_path(device.machine, device.build) else { return }
        let cached = String(cString: cachedPtr)
        if FileManager.default.fileExists(atPath: cached) { return }
        guard let src = Bundle.main.url(forResource: Self.bundledResource, withExtension: "json"),
              let data = try? Data(contentsOf: src) else { return }
        try? FileManager.default.createDirectory(atPath: (cached as NSString).deletingLastPathComponent,
                                                 withIntermediateDirectories: true)
        try? data.write(to: URL(fileURLWithPath: cached), options: .atomic)
    }

    // MARK: - Проверка

    /// Только проверки, ничего не пишет в ядро.
    @discardableResult
    func check() -> Bool {
        let m = device.machine
        let b = device.build
        guard !m.isEmpty, !b.isEmpty else {
            supported = false
            reason = "Не удалось определить устройство"
            return false
        }
        // iOS 27.3+: баг Terminus закрыт Apple, профилей под это нет.
        if device.osVersion.compare("27.3", options: .numeric) != .orderedAscending {
            supported = false
            reason = "iOS \(device.osVersion): баг Terminus закрыт Apple (поддержка 27.0–27.2.1)"
            return false
        }
        if lara_profile_supported(m, b) {
            supported = true
            reason = ""
            if let raw = lara_profile_selected_source() { source = String(cString: raw) }
            return true
        }
        // Профиля для пары нет (ни в кеше, ни вшитого).
        supported = false
        reason = "Нет профиля для \(m) / \(b). Поддержка: iOS 27.0–27.2.1, iPhone 11 … Duo, iPad"
        return false
    }

    /// Применить выбранный профиль к глобалам (для UI-готовности).
    @discardableResult
    func apply() -> Bool {
        let m = device.machine
        let b = device.build
        guard lara_profile_init(m, b), lara_profile_ready() else {
            supported = false
            reason = "Профиль не применился"
            return false
        }
        supported = true
        if let raw = lara_profile_selected_source() { source = String(cString: raw) }
        return true
    }
}
