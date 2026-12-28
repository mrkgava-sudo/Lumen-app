//
//  TweakJournal.swift
//  Lumen — журнал транзакций шрифтов
//
//  Единственное, что Lumen пишет на диск, — четыре файла шрифтов в
//  /System/Library/Fonts/Core. Этот журнал — их бухгалтерия: до записи
//  ставится stage = "writing", после проверки — "applied", после
//  подтверждения сессией запись удаляется. Если приложение нашли с
//  "writing" — значит, запись прервалась и оригинал надо вернуть.
//

import Foundation
import Combine

final class TweakJournal: ObservableObject {
    static let shared = TweakJournal()

    struct Entry: Codable, Identifiable, Equatable {
        var id: String { target }
        let target: String
        var sourceName: String
        var originalSHA256: String
        var patchedSHA256: String
        var stage: String          // "writing" | "applied"
        var date: Date
    }

    private struct File: Codable {
        var entries: [Entry] = []
    }

    @Published private(set) var entries: [Entry] = []

    private let url: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("lumen_journal.json")
    }()

    private init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            entries = []
            return
        }
        entries = file.entries.sorted { $0.date < $1.date }
    }

    private func persist() {
        let file = File(entries: entries)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(file) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func entry(for target: String) -> Entry? {
        entries.first { $0.target == target }
    }

    var pendingWriting: [Entry] { entries.filter { $0.stage == "writing" } }
    var pendingApplied: [Entry] { entries.filter { $0.stage == "applied" } }
    var hasOpenEntries: Bool { !entries.isEmpty }
    var isClean: Bool { entries.isEmpty }
    var targets: [String] { entries.map { $0.target } }

    func beginWriting(target: String, sourceName: String, originalSHA256: String, patchedSHA256: String) {
        entries.removeAll { $0.target == target }
        entries.append(Entry(target: target, sourceName: sourceName,
                             originalSHA256: originalSHA256, patchedSHA256: patchedSHA256,
                             stage: "writing", date: Date()))
        persist()
    }

    func markApplied(target: String) {
        guard let i = entries.firstIndex(where: { $0.target == target }) else { return }
        entries[i].stage = "applied"
        persist()
    }

    func confirm(target: String) {
        entries.removeAll { $0.target == target && $0.stage == "applied" }
        persist()
    }

    func remove(target: String) {
        entries.removeAll { $0.target == target }
        persist()
    }

    func reset() {
        entries = []
        persist()
    }
}
