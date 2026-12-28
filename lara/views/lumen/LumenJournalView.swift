//
//  LumenJournalView.swift
//  Lumen — журнал (моноширинный лог)
//

import SwiftUI

struct LumenJournalView: View {
    @ObservedObject var logger = globallogger
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LumenBackground()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Журнал")
                        .font(LumenTheme.display(22))
                        .foregroundStyle(LumenTheme.text)
                    Spacer()
                    Button("Закрыть") { dismiss() }
                        .font(LumenTheme.rounded(14, .semibold))
                        .foregroundStyle(LumenTheme.accent)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)

                ScrollViewReader { sp in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(logger.logs.enumerated()), id: \.offset) { idx, line in
                                Text(line.isEmpty ? " " : line)
                                    .font(LumenTheme.mono(11))
                                    .foregroundStyle(LumenTheme.sub)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(idx)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 24)
                    }
                    .onAppear {
                        let last = max(0, logger.logs.count - 1)
                        sp.scrollTo(last, anchor: .bottom)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
