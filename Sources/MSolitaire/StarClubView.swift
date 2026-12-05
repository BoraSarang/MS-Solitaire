// StarClubView.swift — 별 클럽 레벨·보상 트랙·배지.

import SwiftUI
import MSolitaireKit

struct StarClubView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss

    private let gold = Color(hex: "#E0B84C")
    private let ink = Color(hex: "#161208")

    private var level: Int { controller.starLevel }
    private var stars: Int { controller.totalStars }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                levelCard
                rewardsSection
                honorSection
                badgesSection
                Text(L("starclub.note"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 800, height: 670)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: 머리말

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 9) {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(gold)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("starclub.title"))
                        .font(.system(size: 20, weight: .bold))
                    Text(L("starclub.subtitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            let statuses = controller.achievementStatuses()
            let unlocked = statuses.filter(\.unlocked).count
            Text(LF("starclub.badge.count", unlocked, statuses.count))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(Color.secondary.opacity(0.09)))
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
    }

    // MARK: 레벨

    private var levelCard: some View {
        let honor = StarClub.honor(for: stars)
        let isHonor = honor > 0
        let maxHonor = honor >= StarClub.maxHonor
        let progress = isHonor
            ? (maxHonor ? StarClub.hallProgress(stars) : StarClub.honorProgress(stars))
            : StarClub.progress(stars)

        return HStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "#F5D67C"), Color(hex: "#B9872C")],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().stroke(Color.white.opacity(0.45), lineWidth: 1))
                VStack(spacing: -1) {
                    Text(isHonor ? L("starclub.honor.short").uppercased() : "LV")
                        .font(.system(size: isHonor ? 7 : 8, weight: .bold))
                        .tracking(isHonor ? 0.4 : 1)
                        .foregroundStyle(ink.opacity(0.65))
                    Text(isHonor ? StarClub.honorRoman(honor) : "\(level)")
                        .font(.system(size: isHonor ? 22 : 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                }
            }
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(isHonor ? LF("starclub.honor.level", StarClub.honorRoman(honor))
                                 : LF("starclub.level", level))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Palette.textPrimary)
                    Text(L(isHonor ? StarClub.honorTitleKey(honor)
                                   : StarClub.titleKey(for: level)))
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.5)
                        .foregroundStyle(ink)
                        .padding(.horizontal, 7)
                        .frame(height: 17)
                        .background(Capsule().fill(gold))
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: "#F5D67C"), Color(hex: "#C99A38")],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geo.size.width * progress))
                    }
                }
                .frame(height: 6)

                HStack(spacing: 6) {
                    if honor == 0 {
                        Text(LF("starclub.toNext", StarClub.starsToNext(stars), level + 1))
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textDim)
                    } else if honor < StarClub.maxHonor {
                        Text(LF("starclub.honor.toNext", StarClub.starsToNextHonor(stars),
                                StarClub.honorRoman(honor + 1)))
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textDim)
                    } else {
                        Text(LF("starclub.honor.hall.line", StarClub.hallTier(for: stars),
                                StarClub.starsToNextHall(stars)))
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textDim)
                    }

                    if honor == 0, let reward = StarClub.nextReward(after: stars) {
                        Text("·")
                            .foregroundStyle(Palette.textDim)
                        Text(LF("starclub.next.reward",
                                L(reward.titleKey), reward.level))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(gold)
                    } else if honor > 0, let reward = StarClub.nextHonorReward(after: stars) {
                        Text("·")
                            .foregroundStyle(Palette.textDim)
                        Text(LF("starclub.honor.next.reward", L(reward.titleKey),
                                StarClub.honorRoman(reward.honor)))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(gold)
                    }
                }
            }

            Spacer(minLength: 10)

            VStack(alignment: .trailing, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(gold)
                    Text("\(stars)")
                        .font(.system(size: 30, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.textPrimary)
                }
                Text(L("starclub.stars.total"))
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Palette.textDim)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(hex: "#16301F"), Color(hex: "#0A160F")],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(gold.opacity(0.30), lineWidth: 1)
                )
        )
    }

    // MARK: 보상

    private var rewardsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(L("starclub.rewards"),
                         trailing: L("starclub.rewards.note"))

            let rewards = StarClub.rewards
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(chunks(rewards, size: 6).enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(row) { reward in
                            rewardTile(reward)
                        }
                    }
                }
            }
        }
    }

    private func rewardTile(_ reward: StarReward) -> some View {
        let unlocked = reward.level <= level
        return VStack(spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: unlocked ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 8))
                Text("Lv.\(reward.level)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(unlocked ? gold : Color.secondary)

            rewardIcon(reward)
                .frame(width: 22, height: 24)

            Text(L(reward.titleKey))
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(L(reward.detailKey))
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(unlocked ? gold.opacity(0.13) : Color.secondary.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(unlocked ? gold.opacity(0.35) : Color.clear, lineWidth: 1)
                )
        )
        .opacity(unlocked ? 1 : 0.62)
    }

    @ViewBuilder
    private func rewardIcon(_ reward: StarReward) -> some View {
        switch reward.kind {
        case .table(let key):
            TableSwatch(key: key)
                .frame(width: 20, height: 20)
        case .back(let key):
            BackPreview(key: key)
                .frame(width: 16, height: 22)
        case .badge:
            Image(systemName: reward.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(gold)
        }
    }

    // MARK: 명예 보상

    private var honorSection: some View {
        let honor = StarClub.honor(for: stars)
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle(L("starclub.honor.rewards"),
                         trailing: L("starclub.honor.rewards.note"))

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    ForEach(StarClub.honorRewards) { reward in
                        honorTile(reward, honor: honor)
                    }
                }
            }
        }
    }

    private func honorTile(_ reward: HonorReward, honor: Int) -> some View {
        let unlocked = honor >= reward.honor
        return VStack(spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: unlocked ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 8))
                Text(L("starclub.honor.short") + " \(StarClub.honorRoman(reward.honor))")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(unlocked ? gold : Color.secondary)

            honorIcon(reward)
                .frame(width: 22, height: 24)

            Text(L(reward.titleKey))
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(L(reward.detailKey))
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(unlocked ? gold.opacity(0.13) : Color.secondary.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(unlocked ? gold.opacity(0.35) : Color.clear, lineWidth: 1)
                )
        )
        .opacity(unlocked ? 1 : 0.62)
    }

    @ViewBuilder
    private func honorIcon(_ reward: HonorReward) -> some View {
        switch reward.kind {
        case .table(let key):
            TableSwatch(key: key)
                .frame(width: 20, height: 20)
        case .back(let key):
            BackPreview(key: key)
                .frame(width: 16, height: 22)
        case .badge:
            Image(systemName: reward.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(gold)
        }
    }

    // MARK: 배지

    private var badgesSection: some View {
        let statuses = controller.achievementStatuses()
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle(L("starclub.badges"), trailing: nil)

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(chunks(statuses, size: 6).enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(row) { status in
                            badgeTile(status)
                        }
                    }
                }
            }
        }
    }

    private func badgeTile(_ status: AchievementStatus) -> some View {
        VStack(spacing: 3) {
            ZStack {
                Circle()
                    .fill(status.unlocked ? gold.opacity(0.20) : Color.secondary.opacity(0.10))
                Image(systemName: status.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(status.unlocked ? gold : Color.secondary.opacity(0.7))
            }
            .frame(width: 26, height: 26)

            Text(L(status.titleKey))
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(status.target > 1
                 ? "\(status.clampedProgress)/\(status.target)"
                 : (status.unlocked ? L("starclub.unlocked") : L("starclub.locked")))
                .font(.system(size: 8, weight: status.unlocked ? .semibold : .regular,
                              design: .monospaced))
                .foregroundStyle(status.unlocked ? gold : Color.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(status.unlocked ? gold.opacity(0.10) : Color.secondary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(status.unlocked ? gold.opacity(0.30)
                                                : Color.secondary.opacity(0.12),
                                lineWidth: 1)
                )
        )
        .help(L(status.detailKey))
    }

    // MARK: 조각

    private func sectionTitle(_ title: String, trailing: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chunks<T>(_ items: [T], size: Int) -> [[T]] {
        stride(from: 0, to: items.count, by: size).map {
            Array(items[$0..<min($0 + size, items.count)])
        }
    }
}
