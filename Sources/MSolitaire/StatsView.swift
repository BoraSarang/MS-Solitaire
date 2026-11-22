// StatsView.swift — 게임별 전적.

import SwiftUI
import MSolitaireKit

struct StatsView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L("stats.title"))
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

            Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 10) {
                GridRow {
                    Text("").gridCellAnchor(.leading)
                    columnTitle(L("stats.rank"))
                    columnTitle(L("stats.played"))
                    columnTitle(L("stats.won"))
                    columnTitle(L("stats.rate"))
                    columnTitle(L("stats.best.score"))
                    columnTitle(L("stats.best.time"))
                }
                Divider()
                ForEach(GameKind.allCases, id: \.self) { kind in
                    let stat = controller.stats.stat(kind)
                    GridRow {
                        HStack(spacing: 8) {
                            Text(L(kind.titleKey))
                                .font(.system(size: 13, weight: .semibold))
                            DifficultyBadge(tier: controller.difficultyTier(for: kind),
                                            compact: true)
                            Text(L(kind.subtitleKey))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .gridCellAnchor(.leading)
                        rankCell(wins: stat.won)
                        value("\(stat.played)")
                        value("\(stat.won)")
                        value(percent(stat.winRate))
                        value(stat.bestScore > 0 ? "\(stat.bestScore)" : L("stats.none"))
                        value(timeText(stat.bestTime))
                    }
                }
            }
            .font(.system(size: 13))

            if controller.stats.games.values.allSatisfy({ $0.played == 0 }) {
                Text(L("stats.empty"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 700, height: 400)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// 게임별 랭크와 다음 랭크까지 남은 승리 수.
    private func rankCell(wins: Int) -> some View {
        let level = GameRank.level(wins: wins)
        return VStack(alignment: .trailing, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: GameRank.icon(level))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Palette.chromeLine)
                Text(L(GameRank.titleKey(level)))
                    .font(.system(size: 11, weight: .semibold))
            }
            if let next = GameRank.winsToNext(wins) {
                Text(LF("rank.next", next.remaining))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            } else {
                Text(L("rank.max"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .help(LF("rank.help", L(GameRank.titleKey(level)), wins))
    }

    private func columnTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(.secondary)
    }

    private func value(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, design: .monospaced))
    }

    private func percent(_ value: Double) -> String {
        value > 0 ? String(format: "%.0f%%", value * 100) : L("stats.none")
    }

    private func timeText(_ seconds: Int) -> String {
        guard seconds > 0 else { return L("stats.none") }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
