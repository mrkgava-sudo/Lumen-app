//
//  LumenApp.swift
//  Lumen — точка входа и жизненный цикл
//
//  Инициализация и lifecycle перенесены из lara/lara.swift: профиль, offsets,
//  suspendForBackground под background-task, handleSceneBecameActive,
//  terminateForLifecycle. Свой оверлей респринга (поверх механизма respring.party).
//

import SwiftUI
import UniformTypeIdentifiers
import Darwin
import UIKit

var weonadebugbuild_pjbweouttahereexclamationmark: Bool = false
var gAutorunMode: Bool = false

@main
struct LumenApp: App {
    @StateObject private var mgr = laramgr.shared
    @StateObject private var model = LumenModel.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var bootstrapped = false

    init() {
        #if DEBUG
        weonadebugbuild_pjbweouttahereexclamationmark = true
        #endif
        // фикс пикера файлов (как в lara)
        if let fixMethod = class_getInstanceMethod(
            UIDocumentPickerViewController.self,
            #selector(UIDocumentPickerViewController.fix_init(forOpeningContentTypes:asCopy:))),
           let origMethod = class_getInstanceMethod(
            UIDocumentPickerViewController.self,
            #selector(UIDocumentPickerViewController.init(forOpeningContentTypes:asCopy:))) {
            method_exchangeImplementations(origMethod, fixMethod)
        }
        globallogger.capture()
    }

    var body: some Scene {
        WindowGroup {
            LumenHomeView()
                .environmentObject(mgr)
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .overlay {
                    if mgr.showrespring {
                        LumenRespringOverlay()
                    }
                }
                .onAppear(perform: bootstrapOnce)
                .onChange(of: scenePhase, perform: handleScenePhase)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    mgr.terminateForLifecycle()
                }
        }
    }

    private func bootstrapOnce() {
        guard !bootstrapped else { return }
        bootstrapped = true
        // Быстрый старт: проверка профиля по кешу/вшитому — сразу, сеть — потом фоном.
        ProfileService.shared.installBundledFallbackIfNeeded()
        offsets_init()
        init_offsets()
        LumenModel.shared.bootstrap()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            LumenModel.shared.autoStartIfNeeded()
        }
        DispatchQueue.global(qos: .utility).async {
            _ = RemoteProfileUpdater.shared.ensureProfileForStartup()
            DispatchQueue.main.async {
                offsets_init()
                init_offsets()
                if !LumenModel.shared.sessionActive && !LumenModel.shared.starting {
                    LumenModel.shared.bootstrap()
                }
            }
        }
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .inactive:
            if !GravityTweak.shared.isActive && !GravityTweak.shared.armed { suspendForBackground("inactive") }
        case .background:
            if GravityTweak.shared.isActive || GravityTweak.shared.armed {
                GravityTweak.shared.scheduleBackgroundAutoRestore()
            } else {
                suspendForBackground("background")
            }
            globallogger.stopcapture()
        case .active:
            GravityTweak.shared.cancelBackgroundAutoRestore()
            globallogger.capture()
            LumenModel.shared.onForeground()
        @unknown default:
            break
        }
    }

    /// Уходим в фон: RemoteCall и carrier аккуратно снимаются под background-task,
    /// как в lara (это защищает от зависания SpringBoard при убийстве из свитчера).
    private func suspendForBackground(_ reason: String) {
        var bgTask = UIBackgroundTaskIdentifier.invalid
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "lumen-suspend") {
            if bgTask != .invalid {
                UIApplication.shared.endBackgroundTask(bgTask)
                bgTask = .invalid
            }
        }
        mgr.suspendForBackground {
            mgr.parkCarrierForBackground()
            if bgTask != .invalid {
                UIApplication.shared.endBackgroundTask(bgTask)
                bgTask = .invalid
            }
        }
    }
}

/// Свой экран респринга: механизм respring.party (WKWebView) под нашей надписью.
struct LumenRespringOverlay: View {
    var body: some View {
        ZStack {
            Color.black
            respringview()
                .brightness(-1.0)
            VStack(spacing: 14) {
                ProgressView()
                    .tint(LumenTheme.accent)
                Text("Возвращаю SpringBoard…")
                    .font(LumenTheme.rounded(17, .semibold))
                    .foregroundStyle(LumenTheme.text)
                Text("пара секунд")
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            }
        }
        .ignoresSafeArea()
    }
}

// фикс пикера файлов
extension UIDocumentPickerViewController {
    @objc func fix_init(forOpeningContentTypes contentTypes: [UTType], asCopy: Bool) -> UIDocumentPickerViewController {
        return fix_init(forOpeningContentTypes: contentTypes, asCopy: true)
    }
}

// строки как ошибки (используется в lara-коде)
extension String: @retroactive Error {}
