//
//  FontTweak.swift
//  Lumen — шрифты и циферблат: транзакционная запись с бэкапом и откатом
//
//  Цели: SFUI.ttf (системный), SFUIItalic.ttf (курсив), SFUIMono.ttf (моно),
//  ADTNumeric.ttc (часы экрана блокировки).
//
//  Порядок применения:
//   1) проверка исходника и чтение оригинала;
//   2) бэкап оригинала в Documents/Fonts/Originals (пишется один раз);
//   3) адаптация шрифта (fontpatch_adapt) и проверка результата CoreText;
//   4) журнал: stage = writing;
//   5) запись (lara_overwritefile) и сверка чтением (префикс == патч, хвост — нули);
//   6) журнал: stage = applied; flush кэшей шрифтов; дальше — респринг.
//  Ошибка на шаге 5 — оригинал сразу возвращается из бэкапа.
//

import Foundation
import Combine
import CoreText
import CryptoKit

final class FontTweak: ObservableObject {
    static let shared = FontTweak()

    enum Target: String, CaseIterable, Identifiable {
        case system, italic, mono, clock

        var id: String { rawValue }

        var path: String {
            switch self {
            case .system: return laramgr.fontpath
            case .italic: return laramgr.italicfontpath
            case .mono: return laramgr.monofontpath
            case .clock: return "/System/Library/Fonts/Core/ADTNumeric.ttc"
            }
        }

        var title: String {
            switch self {
            case .system: return "Системный"
            case .italic: return "Курсив"
            case .mono: return "Моно"
            case .clock: return "Циферблат"
            }
        }

        var fileName: String { (path as NSString).lastPathComponent }

        /// Системный шрифт — повышенный риск (весь интерфейс), циферблат — безопасно.
        var risky: Bool { self != .clock }
    }

    struct Outcome {
        let ok: Bool
        let message: String
    }

    private let fm = FileManager.default

    private var docs: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    var fontsDir: URL { docs.appendingPathComponent("Fonts", isDirectory: true) }
    var originalsDir: URL { fontsDir.appendingPathComponent("Originals", isDirectory: true) }

    // MARK: - Утилиты

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func digits(from buf: [CChar]) -> String { String(cString: buf) }

    func backupURL(for target: String) -> URL {
        originalsDir.appendingPathComponent((target as NSString).lastPathComponent)
    }

    func hasBackup(for target: String) -> Bool {
        fm.fileExists(atPath: backupURL(for: target).path)
    }

    /// Защищённые цели (эмодзи и системно-критичные шрифты) не трогаем.
    static func isBlockedTarget(_ path: String) -> Bool {
        let blocked = ["/coreaddition/", "applecoloremoji", "/keyboard", "/keyboards/", "lastresort", "symbol"]
        let lower = path.lowercased()
        return blocked.contains { lower.contains($0) }
    }

    /// Проверка исходного файла шрифта (расширение, магия, CoreText).
    static func validateSourceFont(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        guard ["ttf", "otf", "ttc"].contains(ext) else {
            return "Поддерживаются только .ttf, .otf и .ttc"
        }
        guard let data = try? Data(contentsOf: url), data.count >= 12 else {
            return "Файл шрифта пустой или не читается"
        }
        let magic = [UInt8](data.prefix(4))
        let ascii = String(bytes: magic, encoding: .ascii) ?? ""
        let validMagic = magic == [0, 1, 0, 0] || ascii == "true" || ascii == "OTTO" || ascii == "ttcf"
        guard validMagic else { return "Это не TrueType/OpenType шрифт" }
        let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
        guard let descs, !descs.isEmpty else { return "CoreText не смог прочитать шрифт" }
        return nil
    }

    /// Адаптированный шрифт обязан читаться CoreText до записи.
    static func coreTextCanRead(_ data: Data) -> Bool {
        let descs = CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor]
        return !(descs ?? []).isEmpty
    }

    // MARK: - Чтение/импорт

    /// Читает файл цели: напрямую, а в песочнице — через VFS.
    func readTarget(_ path: String) -> Data? {
        if let d = try? Data(contentsOf: URL(fileURLWithPath: path)), !d.isEmpty { return d }
        let mgr = laramgr.shared
        if mgr.vfsready, let d = mgr.vfsread(path: path, maxSize: 32 * 1024 * 1024), !d.isEmpty { return d }
        return nil
    }

    func importFont(from url: URL) -> URL? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try fm.createDirectory(at: fontsDir, withIntermediateDirectories: true)
        } catch { return nil }
        let dest = fontsDir.appendingPathComponent(url.lastPathComponent)
        try? fm.removeItem(at: dest)
        do { try fm.copyItem(at: url, to: dest) } catch { return nil }
        return dest
    }

    func listImportedFonts() -> [URL] {
        let files = (try? fm.contentsOfDirectory(at: fontsDir, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { ["ttf", "otf", "ttc"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    // MARK: - Применение

    /// Применяет шрифт к цели. Тяжёлая операция — вызывать не с главного потока.
    func apply(target: Target, source: URL) -> Outcome {
        let mgr = laramgr.shared
        guard mgr.vfsready || mgr.sbxready else {
            return Outcome(ok: false, message: "Сначала запусти сессию (VFS/SBX)")
        }
        if Self.isBlockedTarget(target.path) {
            return Outcome(ok: false, message: "Защищённая цель — не трогаем")
        }
        if let why = Self.validateSourceFont(source) {
            return Outcome(ok: false, message: why)
        }
        guard let original = readTarget(target.path), !original.isEmpty else {
            return Outcome(ok: false, message: "Не удалось прочитать текущий шрифт")
        }

        // 1) Бэкап оригинала (один раз, никогда не перезаписывается).
        let backup = backupURL(for: target.path)
        do {
            try fm.createDirectory(at: originalsDir, withIntermediateDirectories: true)
            if !fm.fileExists(atPath: backup.path) {
                try original.write(to: backup, options: .atomic)
            }
        } catch {
            return Outcome(ok: false, message: "Не удалось сохранить оригинал")
        }
        // Отпечаток всегда считаем с бэкапа (первый оригинал), а не с текущего файла.
        let backupSha = (try? Data(contentsOf: backup)).map { Self.sha256($0) } ?? Self.sha256(original)

        // 2) Адаптация под оси системного шрифта (и каждое лицо коллекции для часов).
        var outBuf = [CChar](repeating: 0, count: 1024)
        var noteBuf = [CChar](repeating: 0, count: 512)
        let adapted = target.path.withCString { tp in
            source.path.withCString { sp in
                cy_fontpatch_adapt_file(tp, sp, &outBuf, outBuf.count, &noteBuf, noteBuf.count)
            }
        }
        guard adapted else {
            let msg = Self.digits(from: noteBuf)
            return Outcome(ok: false, message: msg.isEmpty ? "Шрифт не адаптировался" : msg)
        }
        let outPath = Self.digits(from: outBuf)
        let note = Self.digits(from: noteBuf)
        defer { try? fm.removeItem(atPath: outPath) }

        guard let patched = try? Data(contentsOf: URL(fileURLWithPath: outPath)), !patched.isEmpty else {
            return Outcome(ok: false, message: "Не удалось прочитать адаптированный шрифт")
        }
        guard patched.count <= original.count else {
            return Outcome(ok: false, message: "Шрифт больше оригинала (\(patched.count) > \(original.count) байт)")
        }
        guard Self.coreTextCanRead(patched) else {
            return Outcome(ok: false, message: "CoreText не прочитал адаптированный шрифт — запись отменена")
        }

        // 3) Журнал: стадия writing — до первой записи в файл.
        let journal = TweakJournal.shared
        journal.beginWriting(target: target.path, sourceName: source.lastPathComponent,
                             originalSHA256: backupSha, patchedSHA256: Self.sha256(patched))

        // 4) Запись.
        let res = mgr.lara_overwritefile(target: target.path, data: patched)
        guard res.ok else {
            journal.remove(target: target.path)
            return Outcome(ok: false, message: "Запись не прошла: \(res.message)")
        }

        // 5) Сверка чтением: префикс равен патчу, хвост — нули.
        if let check = readTarget(target.path) {
            let prefixOK = check.count >= patched.count && check.prefix(patched.count) == patched
            let tailOK = check.dropFirst(patched.count).allSatisfy { $0 == 0 }
            if !(prefixOK && tailOK) {
                let back = mgr.lara_overwritefile(target: target.path, data: original)
                lara_flush_font_caches()
                if back.ok { journal.remove(target: target.path) }
                return Outcome(ok: false, message: "Проверка после записи не прошла — оригинал возвращён")
            }
        }

        journal.markApplied(target: target.path)
        lara_flush_font_caches()
        return Outcome(ok: true, message: note.isEmpty ? "Готово" : "Готово: \(note)")
    }

    // MARK: - Возврат оригинала

    /// Возвращает оригинал цели из бэкапа. Тяжёлая операция.
    @discardableResult
    func restoreOriginal(targetPath: String) -> Bool {
        let mgr = laramgr.shared
        guard mgr.vfsready || mgr.sbxready else { return false }
        let backup = backupURL(for: targetPath)
        guard let original = try? Data(contentsOf: backup), !original.isEmpty else { return false }
        // Защита: откатываемся только если бэкап совпадает с записанным отпечатком.
        if let entry = TweakJournal.shared.entry(for: targetPath),
           !entry.originalSHA256.isEmpty,
           entry.originalSHA256 != Self.sha256(original) {
            return false
        }
        let res = mgr.lara_overwritefile(target: targetPath, data: original)
        guard res.ok else { return false }
        if let check = readTarget(targetPath) {
            let prefixOK = check.count >= original.count && check.prefix(original.count) == original
            let tailOK = check.dropFirst(original.count).allSatisfy { $0 == 0 }
            if !(prefixOK && tailOK) { return false }
        }
        TweakJournal.shared.remove(target: targetPath)
        lara_flush_font_caches()
        return true
    }

    /// Возвращает все цели, которые числятся в журнале (и имеют бэкап).
    func restoreAll() -> (ok: Int, failed: Int) {
        var ok = 0
        var failed = 0
        for target in TweakJournal.shared.targets {
            if restoreOriginal(targetPath: target) { ok += 1 } else { failed += 1 }
        }
        return (ok, failed)
    }

    /// Заменён ли шрифт по журналу.
    func isReplaced(_ target: Target) -> Bool {
        TweakJournal.shared.entry(for: target.path) != nil
    }

    // MARK: - Превью

    /// Регистрирует шрифт для превью в приложении и возвращает имя семейства.
    static func previewFamily(for url: URL) -> String? {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descs.first else { return nil }
        let family = CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String
        return family
    }
}
