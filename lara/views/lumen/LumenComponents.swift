//
//  LumenComponents.swift
//  Lumen — базовые элементы собственного визуала
//

import SwiftUI

struct LumenBackground: View {
    var body: some View {
        ZStack {
            LumenTheme.bg.ignoresSafeArea()
            RadialGradient(colors: [LumenTheme.bgGlow.opacity(0.85), .clear],
                           center: .top, startRadius: 8, endRadius: 430)
                .ignoresSafeArea()
        }
    }
}

struct LumenCard<Content: View>: View {
    var title: String?
    var icon: String?
    var tint: Color
    let content: () -> Content

    init(title: String? = nil, icon: String? = nil, tint: Color = LumenTheme.accent,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 10) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(tint)
                            .frame(width: 30, height: 30)
                            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    Text(title)
                        .font(LumenTheme.rounded(17, .bold))
                        .foregroundStyle(LumenTheme.text)
                    Spacer()
                }
            }
            content()
        }
        .padding(LumenTheme.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LumenTheme.card, in: RoundedRectangle(cornerRadius: LumenTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: LumenTheme.cardRadius, style: .continuous)
                .stroke(LumenTheme.stroke, lineWidth: 1)
        )
    }
}

struct LumenPill: View {
    let text: String
    var color: Color = LumenTheme.sub

    var body: some View {
        Text(text)
            .font(LumenTheme.mono(11))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.12), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.25), lineWidth: 1))
            .lineLimit(1)
    }
}

struct LumenButton: View {
    enum Style { case primary, secondary, danger, ghost }

    let title: String
    var icon: String? = nil
    var style: Style = .primary
    var disabled: Bool = false
    var busy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy {
                    ProgressView().tint(fg).scaleEffect(0.8)
                } else if let icon {
                    Image(systemName: icon).font(.system(size: 13, weight: .bold))
                }
                Text(title).font(LumenTheme.rounded(14, .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(bgcolor, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(strokecolor, lineWidth: 1)
            )
            .opacity(disabled ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled || busy)
    }

    private var fg: Color {
        switch style {
        case .primary: return Color.black.opacity(0.85)
        case .secondary: return LumenTheme.text
        case .danger: return LumenTheme.bad
        case .ghost: return LumenTheme.sub
        }
    }

    private var bgcolor: Color {
        switch style {
        case .primary: return LumenTheme.accent
        case .secondary: return LumenTheme.cardHi
        case .danger: return LumenTheme.bad.opacity(0.12)
        case .ghost: return .clear
        }
    }

    private var strokecolor: Color {
        switch style {
        case .primary: return .clear
        case .secondary: return LumenTheme.stroke
        case .danger: return LumenTheme.bad.opacity(0.3)
        case .ghost: return LumenTheme.stroke
        }
    }
}

/// Маленькая строка «подпись — значение» для нижней полосы безопасности.
struct LumenStatLine: View {
    let label: String
    let value: String
    var good: Bool? = nil

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: good == true ? "checkmark.circle.fill" : (good == false ? "xmark.circle.fill" : "circle"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(good == true ? LumenTheme.good : (good == false ? LumenTheme.bad : LumenTheme.faint))
            Text(label).font(LumenTheme.mono(11)).foregroundStyle(LumenTheme.sub)
            Spacer(minLength: 4)
            Text(value).font(LumenTheme.mono(11)).foregroundStyle(LumenTheme.text)
        }
    }
}

struct LumenSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(LumenTheme.rounded(13, .medium)).foregroundStyle(LumenTheme.sub)
                Spacer()
                Text(String(format: "%.2f", value)).font(LumenTheme.mono(11)).foregroundStyle(LumenTheme.text)
            }
            Slider(value: $value, in: range, step: step).tint(LumenTheme.accent)
        }
    }
}
