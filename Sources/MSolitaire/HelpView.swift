// HelpView.swift — 게임별 규칙과 단축키.

import SwiftUI
import MSolitaireKit

struct HelpView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("help.title"))
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text(L("action.close"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.secondary.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }

            Text(L("help.intro"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(GameKind.allCases, id: \.self) { kind in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(L("help.\(kind.rawValue.lowercased()).title"))
                                .font(.system(size: 13, weight: .semibold))
                            DifficultyBadge(tier: controller.difficultyTier(for: kind),
                                            compact: true)
                        }
                        Text(L("help.\(kind.rawValue.lowercased()).body"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("help.daily.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L("help.daily.body"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("help.collections.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L("help.collections.body"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("help.adventure.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L("help.adventure.body"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("help.auto.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L("help.auto.body"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(L("help.shortcuts"))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 620, height: 740)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
