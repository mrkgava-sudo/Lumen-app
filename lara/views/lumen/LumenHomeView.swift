//
//  LumenHomeView.swift
//  Lumen — главный экран: сессия, три карточки, безопасность
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct LumenHomeView: View {
    @EnvironmentObject var mgr: laramgr
    @EnvironmentObject var model: LumenModel
    @ObservedObject var gravity = GravityTweak.shared
    @ObservedObject var fonts = FontTweak.shared
    @ObservedObject var journal = TweakJournal.shared

    enum FontKind: String, CaseIterable, Identifiable {
        case system = "Системный"
        case italic = "Курсив"
        case mono = "Моно"
        var id: String { rawValue }
        var target: FontTweak.Target {
            switch self {
            case .system: return .system
            case .italic: return .italic
            case .mono: return .mono
            }
        }
    }

    enum ImportPurpose { case clock, font }

    enum ConfirmKind: String, Identifiable {
        case clock, font
        var id: String { rawValue }
    }

    @State private var showJournal = false
    @State private var showGravityParams = false
    @State private var fontKind: FontKind = .system
    @State private var clockFontURL: URL?
    @State private var clockFamily: String?
    @State private var fontURL: URL?
    @State private var showImporter = false
    @State private var importPurpose: ImportPurpose = .clock
    @State private var busyFont = false
    @State private var fontMessage = ""
    @State private var pendingConfirm: ConfirmKind?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "HH:mm"
        return f
    }()

    private var allowedTypes: [UTType] {
        [
            UTType(filenameExtension: "ttf") ?? .data,
            UTType(filenameExtension: "otf") ?? .data,
            UTType(filenameExtension: "ttc") ?? .data
        ]
    }

    var body: some View {
        ZStack {
            LumenBackground()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    sessionCard
                    gravityCard
                    clockCard
                    fontsCard
                    safetyCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showJournal) {
            LumenJournalView()
        }
        .sheet(item: $pendingConfirm) { kind in
            confirmSheet(kind)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: allowedTypes, allowsMultipleSelection: false) { result in
            handleImport(result)
        }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("LUMEN")
                    .font(LumenTheme.display(26))
                    .foregroundStyle(LumenTheme.text)
                Text(ProfileService.shared.deviceLine)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            }
            Spacer()
            Button {
                showJournal = true
            } label: {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LumenTheme.sub)
                    .frame(width: 38, height: 38)
                    .background(LumenTheme.card, in: Circle())
                    .overlay(Circle().stroke(LumenTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    // MARK: - Сессия

    private var sessionCard: some View {
        LumenCard {
            HStack(spacing: 8) {
                LumenPill(text: "ядро: \(model.kernelState)",
                          color: mgr.dsready ? LumenTheme.good : LumenTheme.sub)
                LumenPill(text: "SpringBoard: \(model.springBoardState)",
                          color: mgr.rcready ? LumenTheme.good : LumenTheme.sub)
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                LumenPill(text: model.supportText,
                          color: model.supported ? LumenTheme.good : LumenTheme.warn)
                Spacer(minLength: 0)
            }

            if model.sessionActive {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(LumenTheme.good)
                    Text("Сессия активна")
                        .font(LumenTheme.rounded(15, .bold))
                        .foregroundStyle(LumenTheme.text)
                    Spacer()
                }
                Text("VFS ✓  SBX ✓  RemoteCall ✓")
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            } else {
                LumenButton(title: sessionButtonTitle,
                            icon: "bolt.fill",
                            style: .primary,
                            disabled: !model.supported || mgr.dsrunning || model.starting,
                            busy: model.starting) {
                    model.startOrContinue()
                }
            }

            if !model.step.isEmpty && !model.sessionActive {
                Text(model.step)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            }
            if !model.lastError.isEmpty {
                Text(model.lastError)
                    .font(LumenTheme.rounded(12, .medium))
                    .foregroundStyle(LumenTheme.bad)
            }
            if !model.notice.isEmpty {
                Text(model.notice)
                    .font(LumenTheme.rounded(12, .medium))
                    .foregroundStyle(LumenTheme.good)
            }
            if !model.supported {
                Text("Кнопки появятся, когда для этой пары «устройство + сборка» найдётся подписанный профиль. Поддержка: iOS 27.0–27.2.1, iPhone 11 … Duo, iPad.")
                    .font(LumenTheme.rounded(12))
                    .foregroundStyle(LumenTheme.sub)
            }
        }
    }

    private var sessionButtonTitle: String {
        if model.starting { return "Запускаю…" }
        if mgr.dsready { return "Продолжить сессию" }
        return "Запустить"
    }

    // MARK: - Гравитация

    private var gravityCard: some View {
        LumenCard(title: "Гравитация", icon: "arrow.down.circle.fill") {
            Text("Gravity Lite: иконки падают и отскакивают под наклоном телефона. Живёт только в памяти SpringBoard — респринг возвращает сток.")
                .font(LumenTheme.rounded(13))
                .foregroundStyle(LumenTheme.sub)

            HStack(spacing: 10) {
                LumenButton(title: gravity.isActive ? "Стоп" : "Применить",
                            icon: gravity.isActive ? "stop.fill" : "play.fill",
                            style: gravity.isActive ? .secondary : .primary,
                            disabled: !mgr.rcready,
                            busy: gravity.busy) {
                    if gravity.isActive { gravity.stop() } else { gravity.apply() }
                }
                LumenButton(title: "Взрыв",
                            icon: "burst.fill",
                            style: .secondary,
                            disabled: !mgr.rcready || !gravity.isActive) {
                    gravity.explode()
                }
            }

            if !gravity.status.isEmpty {
                Text(gravity.status)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            }
            if gravity.armed && !gravity.isActive {
                Text("Встряхни телефон ещё раз — гравитация вернётся")
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.accent)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showGravityParams.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("Параметры")
                        .font(LumenTheme.rounded(13, .semibold))
                        .foregroundStyle(LumenTheme.accent)
                    Image(systemName: showGravityParams ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(LumenTheme.accent)
                }
            }
            .buttonStyle(.plain)

            if showGravityParams {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Включая док", isOn: $gravity.params.includeDock)
                        .font(LumenTheme.rounded(13, .medium))
                        .foregroundStyle(LumenTheme.sub)
                        .tint(LumenTheme.accent)
                    Toggle("Вращение", isOn: $gravity.params.allowsRotation)
                        .font(LumenTheme.rounded(13, .medium))
                        .foregroundStyle(LumenTheme.sub)
                        .tint(LumenTheme.accent)
                    LumenSlider(title: "Сила", value: $gravity.params.magnitude, range: 0.05...3.0, step: 0.05)
                    LumenSlider(title: "Отскок", value: $gravity.params.bounce, range: 0.0...1.0, step: 0.05)
                    LumenSlider(title: "Трение", value: $gravity.params.friction, range: 0.0...1.0, step: 0.05)
                    LumenSlider(title: "Сопротивление", value: $gravity.params.resistance, range: 0.0...1.0, step: 0.05)
                    LumenSlider(title: "Угловое сопротивление", value: $gravity.params.angularResistance, range: 0.0...1.0, step: 0.05)
                    LumenSlider(title: "Сила взрыва", value: $gravity.params.explosionForce, range: 0.0...1.0, step: 0.05)
                }
            }
        }
    }

    // MARK: - Циферблат

    private var clockCard: some View {
        LumenCard(title: "Циферблат", icon: "clock.fill") {
            HStack(spacing: 8) {
                LumenPill(text: "безопасно", color: LumenTheme.good)
                LumenPill(text: fonts.isReplaced(.clock) ? "заменён" : "сток",
                          color: fonts.isReplaced(.clock) ? LumenTheme.warn : LumenTheme.sub)
                Spacer(minLength: 0)
            }
            Text("Шрифт часов на экране блокировки (ADTNumeric.ttc). Меняется только начертание цифр.")
                .font(LumenTheme.rounded(13))
                .foregroundStyle(LumenTheme.sub)

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(Self.timeFormatter.string(from: ctx.date))
                    .font(clockFamily.map { Font.custom($0, size: 58) } ?? LumenTheme.display(58))
                    .foregroundStyle(LumenTheme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(LumenTheme.cardHi, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if let url = clockFontURL {
                Text(url.lastPathComponent)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.faint)
                    .lineLimit(1)
            }

            HStack(spacing: 10) {
                LumenButton(title: "Выбрать шрифт", icon: "folder", style: .secondary) {
                    importPurpose = .clock
                    showImporter = true
                }
                LumenButton(title: "Применить", icon: "checkmark", style: .primary,
                            disabled: clockFontURL == nil || !(mgr.vfsready || mgr.sbxready) || busyFont, busy: busyFont) {
                    pendingConfirm = .clock
                }
            }
            HStack(spacing: 10) {
                LumenButton(title: "Вернуть оригинал", icon: "arrow.counterclockwise", style: .secondary,
                            disabled: !fonts.hasBackup(for: FontTweak.Target.clock.path) || !(mgr.vfsready || mgr.sbxready) || busyFont) {
                    restore(clock: true)
                }
            }
        }
    }

    // MARK: - Шрифты

    private var fontsCard: some View {
        LumenCard(title: "Шрифты", icon: "textformat") {
            HStack(spacing: 8) {
                LumenPill(text: "повышенный риск", color: LumenTheme.warn)
                LumenPill(text: fonts.isReplaced(fontKind.target) ? "заменён" : "сток",
                          color: fonts.isReplaced(fontKind.target) ? LumenTheme.warn : LumenTheme.sub)
                Spacer(minLength: 0)
            }

            Picker("", selection: $fontKind) {
                ForEach(FontKind.allCases) { k in
                    Text(k.rawValue).tag(k)
                }
            }
            .pickerStyle(.segmented)

            Text("Цель: \(fontKind.target.path)")
                .font(LumenTheme.mono(11))
                .foregroundStyle(LumenTheme.faint)
                .lineLimit(1)

            if let url = fontURL {
                Text(url.lastPathComponent)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.faint)
                    .lineLimit(1)
            }

            HStack(spacing: 10) {
                LumenButton(title: "Выбрать шрифт", icon: "folder", style: .secondary) {
                    importPurpose = .font
                    showImporter = true
                }
                LumenButton(title: "Применить", icon: "checkmark", style: .primary,
                            disabled: fontURL == nil || !(mgr.vfsready || mgr.sbxready) || busyFont, busy: busyFont) {
                    pendingConfirm = .font
                }
            }
            HStack(spacing: 10) {
                LumenButton(title: "Вернуть оригинал", icon: "arrow.counterclockwise", style: .secondary,
                            disabled: !fonts.hasBackup(for: fontKind.target.path) || !(mgr.vfsready || mgr.sbxready) || busyFont) {
                    restore(clock: false)
                }
            }

            if !fontMessage.isEmpty {
                Text(fontMessage)
                    .font(LumenTheme.mono(11))
                    .foregroundStyle(LumenTheme.sub)
            }
        }
    }

    // MARK: - Безопасность

    private var safetyCard: some View {
        LumenCard(title: "Безопасность", icon: "shield.lefthalf.filled", tint: LumenTheme.good) {
            let backups = FontTweak.Target.allCases.filter { fonts.hasBackup(for: $0.path) }.count
            LumenStatLine(label: "оригиналы", value: backups > 0 ? "сохранены (\(backups))" : "—", good: backups > 0 ? true : nil)
            LumenStatLine(label: "журнал", value: journal.isClean ? "чисто" : "записей: \(journal.entries.count)", good: journal.isClean ? true : nil)
            LumenStatLine(label: "автоподхват сессии", value: model.autoResume ? "вкл" : "выкл", good: model.autoResume)

            if journal.hasOpenEntries {
                Text("Шрифт заменён на диске. Перед удалением приложения верни оригиналы.")
                    .font(LumenTheme.rounded(12, .medium))
                    .foregroundStyle(LumenTheme.warn)
            }

            HStack(spacing: 10) {
                LumenButton(title: "Аварийный респринг", icon: "arrow.clockwise", style: .secondary) {
                    model.emergencyRespring()
                }
                LumenButton(title: "Вернуть всё", icon: "arrow.uturn.backward", style: .danger,
                            disabled: !(mgr.vfsready || mgr.sbxready)) {
                    model.restoreEverything()
                }
            }
        }
    }

    // MARK: - Подтверждение

    private func confirmSheet(_ kind: ConfirmKind) -> some View {
        let isClock = kind == .clock
        let target = isClock ? FontTweak.Target.clock : fontKind.target
        let source = isClock ? clockFontURL : fontURL
        return ZStack {
            LumenBackground()
            VStack(alignment: .leading, spacing: 16) {
                Text(isClock ? "Применить циферблат?" : "Применить шрифт?")
                    .font(LumenTheme.display(22))
                    .foregroundStyle(LumenTheme.text)
                Text("Файл \(target.fileName) будет заменён на диске (оригинал сохранится в бэкапе). После записи Lumen сделает респринг. Если что-то пойдёт не так — оригинал вернётся автоматически.")
                    .font(LumenTheme.rounded(14))
                    .foregroundStyle(LumenTheme.sub)
                if let source {
                    Text(source.lastPathComponent)
                        .font(LumenTheme.mono(12))
                        .foregroundStyle(LumenTheme.accent)
                        .lineLimit(1)
                }
                if target.risky {
                    Text("Системный шрифт меняет весь интерфейс — это повышенный риск. Начни лучше с циферблата.")
                        .font(LumenTheme.rounded(12, .medium))
                        .foregroundStyle(LumenTheme.warn)
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    LumenButton(title: "Отмена", style: .secondary) { pendingConfirm = nil }
                    LumenButton(title: "Применить", style: .primary) {
                        pendingConfirm = nil
                        if isClock { applyClock() } else { applyFont() }
                    }
                }
            }
            .padding(22)
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }

    // MARK: - Действия

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        guard let local = FontTweak.shared.importFont(from: url) else {
            fontMessage = "Не удалось скопировать шрифт"
            return
        }
        if let why = FontTweak.validateSourceFont(local) {
            fontMessage = why
            return
        }
        switch importPurpose {
        case .clock:
            clockFontURL = local
            clockFamily = FontTweak.previewFamily(for: local)
            fontMessage = clockFamily == nil ? "CoreText не прочитал шрифт для превью" : "Выбран: \(local.lastPathComponent)"
        case .font:
            fontURL = local
            fontMessage = "Выбран: \(local.lastPathComponent)"
        }
    }

    private func applyClock() {
        guard let url = clockFontURL else { return }
        runFontApply(target: .clock, source: url)
    }

    private func applyFont() {
        guard let url = fontURL else { return }
        runFontApply(target: fontKind.target, source: url)
    }

    private func runFontApply(target: FontTweak.Target, source: URL) {
        guard !busyFont else { return }
        busyFont = true
        fontMessage = "Готовлю шрифт…"
        DispatchQueue.global(qos: .userInitiated).async {
            let out = FontTweak.shared.apply(target: target, source: source)
            DispatchQueue.main.async {
                busyFont = false
                fontMessage = out.message
                if out.ok {
                    model.notice = "\(target.title): записано, делаю респринг"
                    model.emergencyRespring()
                }
            }
        }
    }

    private func restore(clock: Bool) {
        guard !busyFont else { return }
        let target = clock ? FontTweak.Target.clock : fontKind.target
        busyFont = true
        fontMessage = "Возвращаю оригинал…"
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = FontTweak.shared.restoreOriginal(targetPath: target.path)
            DispatchQueue.main.async {
                busyFont = false
                fontMessage = ok ? "Оригинал возвращён, делаю респринг" : "Не удалось вернуть оригинал"
                if ok {
                    model.notice = "\(target.title): оригинал возвращён"
                    model.emergencyRespring()
                }
            }
        }
    }
}
