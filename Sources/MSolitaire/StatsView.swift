// StatsView.swift — 게임별·난이도별 전적.

import SwiftUI
import MSolitaireKit

struct StatsView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss

    /// 난이도 요약 한 줄. 같은 난이도의 변형(예: 클론다이크 3장·스파이더 2무늬)을 합친다.
    private struct DifficultyBucket: Identifiable {
        let tier: Int
        let stat: GameStat

        var id: Int { tier }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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

            Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 8) {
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
                    rows(for: kind)
                }
            }
            .font(.system(size: 13))

            if controller.stats.games.values.allSatisfy({ $0.played == 0 }) {
                Text(L("stats.empty"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
            difficultySummary
        }
        .padding(24)
        .frame(width: 780, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// 게임 합계 행과, 변형이 둘 이상이면 난이도별 행을 함께 그린다.
    @ViewBuilder
    private func rows(for kind: GameKind) -> some View {
        let variants = StatVariants.all(for: kind)
        let stat = controller.stats.stat(kind)

        GridRow {
            HStack(spacing: 8) {
                Text(L(kind.titleKey))
                    .font(.system(size: 13, weight: .semibold))
                if variants.count == 1, let only = variants.first {
                    DifficultyBadge(tier: only.tier, compact: true)
                }
                Text(L(kind.subtitleKey))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .gridCellAnchor(.leading)
            rankCell(wins: stat.won)
            value("\(stat.played)")
            value("\(stat.won)")
            value(percent(stat))
            value(stat.bestScore > 0 ? "\(stat.bestScore)" : L("stats.none"))
            value(timeText(stat.bestTime))
        }

        if variants.count > 1 {
            ForEach(variants) { variant in
                let variantStat = controller.stats.variantStat(variant)
                GridRow {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        DifficultyBadge(tier: variant.tier, compact: true)
                        Text(L(variant.titleKey))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 18)
                    .gridCellAnchor(.leading)
                    value("")
                    value("\(variantStat.played)")
                    value("\(variantStat.won)")
                    value(percent(variantStat))
                    value(variantStat.bestScore > 0 ? "\(variantStat.bestScore)" : L("stats.none"))
                    value(timeText(variantStat.bestTime))
                }
            }

            // v0.7.4 이전 기록은 어떤 난이도였는지 알 수 없다. 합계와 난이도 행의 차이를 따로 보여 준다.
            if let legacy = controller.stats.legacyStat(kind) {
                GridRow {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        Text(L("stats.legacy.row"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 18)
                    .gridCellAnchor(.leading)
                    value("")
                    value("\(legacy.played)")
                    value("\(legacy.won)")
                    value(percent(legacy))
                    value(L("stats.none"))
                    value(L("stats.none"))
                }
            }
        }
    }

    /// 난이도(쉬움·보통·어려움·전문가)별로 합친 승률.
    private var difficultySummary: some View {
        let buckets = difficultyBuckets
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(L("stats.difficulty").uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                if buckets.isEmpty {
                    Text(L("stats.difficulty.empty"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            if !buckets.isEmpty {
                HStack(spacing: 18) {
                    ForEach(buckets) { bucket in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(DifficultyScale.color(bucket.tier))
                                .frame(width: 6, height: 6)
                            Text(L(DifficultyScale.titleKey(bucket.tier)))
                                .font(.system(size: 11, weight: .semibold))
                            Text(LF("stats.difficulty.line", bucket.stat.won,
                                    bucket.stat.played, percent(bucket.stat)))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if controller.stats.legacyPlayed > 0 {
                Text(LF("stats.legacy", controller.stats.legacyPlayed))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var difficultyBuckets: [DifficultyBucket] {
        var totals: [Int: GameStat] = [:]
        for kind in GameKind.allCases {
            for variant in StatVariants.all(for: kind) {
                let stat = controller.stats.variantStat(variant)
                guard stat.played > 0 else { continue }
                var bucket = totals[variant.tier] ?? GameStat()
                bucket.merge(stat)
                totals[variant.tier] = bucket
            }
        }
        return (0...3).compactMap { tier in
            totals[tier].map { DifficultyBucket(tier: tier, stat: $0) }
        }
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

    private func percent(_ stat: GameStat) -> String {
        stat.played > 0 ? String(format: "%.0f%%", stat.winRate * 100) : L("stats.none")
    }

    private func timeText(_ seconds: Int) -> String {
        guard seconds > 0 else { return L("stats.none") }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
