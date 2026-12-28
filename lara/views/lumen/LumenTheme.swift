//
//  LumenTheme.swift
//  Lumen — собственный визуал
//
//  Палитра, шрифты и метрики. Ничего не берём из PartyUI/lara.
//

import SwiftUI

enum LumenTheme {
    // Фон и поверхности
    static let bg = Color(red: 0.045, green: 0.045, blue: 0.062)
    static let bgGlow = Color(red: 0.17, green: 0.105, blue: 0.03)
    static let card = Color(red: 0.098, green: 0.098, blue: 0.122)
    static let cardHi = Color(red: 0.128, green: 0.128, blue: 0.155)
    static let stroke = Color.white.opacity(0.07)

    // Акцент
    static let accent = Color(red: 1.00, green: 0.72, blue: 0.24)
    static let accentDeep = Color(red: 0.96, green: 0.55, blue: 0.16)
    static let accentSoft = Color(red: 1.00, green: 0.72, blue: 0.24).opacity(0.14)

    // Текст
    static let text = Color.white.opacity(0.95)
    static let sub = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.32)

    // Состояния
    static let good = Color(red: 0.42, green: 0.86, blue: 0.55)
    static let bad = Color(red: 0.98, green: 0.42, blue: 0.40)
    static let warn = Color(red: 1.00, green: 0.78, blue: 0.30)

    static let cardRadius: CGFloat = 24
    static let pad: CGFloat = 18

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func mono(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}
