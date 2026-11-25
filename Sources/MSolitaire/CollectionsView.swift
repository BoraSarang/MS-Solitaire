// CollectionsView.swift — 별 클럽 컬렉션(게임별·혼합)과 컬렉션별 도전 목록.

import SwiftUI
import MSolitaireKit

struct CollectionsView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss
    /// `ImageRenderer`는 `ScrollView` 내용을 그리지 못한다. 참고 PNG에서는 스크롤 없이 그린다.
    @Environment(\.snapshotRender) private var snapshotRender

    @State private var selected: String?

    var body: some View {
        VStack(spacing: 0) {
            if let id = selected, let collection = CollectionCatalog.collection(id: id) {
                CollectionDetailView(controller: controller,
                                     collection: collection,
                                     onBack: { selected = nil },
                                     onClose: { dismiss() })
            } else {
                header
                if snapshotRender {
                    overview
                } else {
                    ScrollView(.vertical) {
                        overview
                    }
                    .scrollIndicators(.automatic)
                }
            }
        }
        .frame(width: 920, height: snapshotRender ? 720 : Metrics.sheetHeight(720))
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if selected == nil {
                selected = controller.collectionReturnID
            }
        }
    }

    // MARK: 머리말

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("collection.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(L("collection.subtitle"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(hex: "#C9A227"))
                Text("\(controller.collectionState.totalCrowns)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(L("collection.crowns.total"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Color(hex: "#C9A227").opacity(0.12)))

            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(hex: "#D9A33A"))
                Text("\(controller.collectionState.totalStars)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(L("collection.stars.total"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Color(hex: "#D9A33A").opacity(0.12)))

            closeButton
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private var closeButton: some View {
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

    // MARK: 전체 보기

    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(L(CollectionGroup.game.titleKey),
                          trailing: L("collection.group.game.note"))
            HStack(spacing: 10) {
                ForEach(CollectionCatalog.gameCollections) { collection in
                    collectionCard(collection, compact: true)
                }
            }

            sectionHeader(L(CollectionGroup.mixed.titleKey),
                          trailing: L("collection.group.mixed.note"))
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(rows(CollectionCatalog.mixedCollections, size: 4).enumerated()),
                        id: \.offset) { _, row in
                    GridRow {
                        ForEach(row) { collection in
                            collectionCard(collection, compact: false)
                        }
                        if row.count < 4 {
                            ForEach(0..<(4 - row.count), id: \.self) { _ in
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }

            Text(L("collection.note"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 18)
    }

    private func sectionHeader(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            Spacer()
            Text(trailing)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 카드

    private func collectionCard(_ collection: CollectionDef, compact: Bool) -> some View {
        let progress = controller.collectionState.progress(for: collection)
        let unlocked = controller.isCollectionUnlocked(id: collection.id)
        let accent = Color(hex: collection.accentHex)
        let percent = Int((progress.xp * 100).rounded())
        let unresolved = collection.challenges.filter { challenge in
            guard let result = controller.collectionResult(challengeID: challenge.id) else {
                return false
            }
            return result.outcome != .won || result.stars < challenge.goals.count
        }.count

        return Button {
            if unlocked {
                selected = collection.id
            } else {
                controller.showMessage(LF("msg.collection.locked", collection.unlockLevel))
            }
        } label: {
            VStack(spacing: 0) {
                cover(collection, accent: accent, compact: compact)
                HStack(spacing: 5) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Color(hex: "#E0B84C"))
                    Text("\(progress.crowns)/\(progress.crownTarget)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    Spacer(minLength: 4)
                    Image(systemName: "star.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Color(hex: "#E0B84C"))
                    Text("\(progress.stars)/\(progress.starTarget)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                }
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Color(hex: "#11150F"))

                HStack(spacing: 4) {
                    Text("XP")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Palette.textDim)
                    xpBar(progress.xp, accent: accent)
                    Text("\(percent)%")
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.textDim)
                        .frame(width: 26, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .frame(height: 18)
                .background(Color(hex: "#0B0E09"))
            }
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(unlocked ? accent.opacity(0.55) : Color.secondary.opacity(0.18),
                            lineWidth: 1)
            )
            .overlay(alignment: .center) {
                if !unlocked {
                    lockedOverlay(collection)
                }
            }
            .overlay(alignment: .topTrailing) {
                if unresolved > 0 {
                    Text(LF("retry.unresolved.badge", unresolved))
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(height: 15)
                        .background(Capsule().fill(Palette.danger.opacity(0.92)))
                        .padding(6)
                        .help(L("retry.unresolved.help"))
                }
            }
            .opacity(unlocked ? 1 : 0.72)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .help(L(collection.titleKey))
    }

    private func cover(_ collection: CollectionDef, accent: Color, compact: Bool) -> some View {
        ZStack {
            LinearGradient(colors: [accent.opacity(0.98), accent.opacity(0.52)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Image(systemName: collection.symbol)
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                    Text(L(collection.titleKey))
                        .font(.system(size: compact ? 11 : 12, weight: .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 4) {
                        Text(LF("collection.challenge.count", collection.challengeCount))
                            .font(.system(size: 8))
                            .opacity(0.85)
                        DifficultyBadge(tier: collection.difficultyTier,
                                        onDark: true, compact: true)
                    }
                }
                .foregroundStyle(Color.white)

                Spacer(minLength: 2)

                ZStack {
                    MiniCard(symbol: "suit.spade.fill", color: Palette.black)
                        .rotationEffect(.degrees(-8))
                        .offset(x: -7)
                    MiniCard(symbol: "suit.heart.fill", color: Palette.red)
                        .rotationEffect(.degrees(7))
                        .offset(x: 5)
                }
                .frame(width: 44)
            }
            .padding(.horizontal, 9)
        }
        .frame(height: compact ? 74 : 78)
    }

    private func lockedOverlay(_ collection: CollectionDef) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "lock.fill")
                .font(.system(size: 15, weight: .semibold))
            Text(LF("collection.locked", collection.unlockLevel))
                .font(.system(size: 8, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.62)))
    }

    private func xpBar(_ value: Double, accent: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule()
                    .fill(accent)
                    .frame(width: max(0, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 4)
    }

    private func rows<T>(_ items: [T], size: Int) -> [[T]] {
        stride(from: 0, to: items.count, by: size).map {
            Array(items[$0..<min($0 + size, items.count)])
        }
    }
}

// MARK: - 작은 카드 그림

private struct MiniCard: View {
    let symbol: String
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.white)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(Color.black.opacity(0.14), lineWidth: 0.5)
            )
            .frame(width: 26, height: 36)
            .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
    }
}

// MARK: - 컬렉션 상세

struct CollectionDetailView: View {
    @ObservedObject var controller: GameController
    let collection: CollectionDef
    let onBack: () -> Void
    let onClose: () -> Void

    private var progress: CollectionProgress {
        controller.collectionState.progress(for: collection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            progressCard
            challengeList
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                    Text(L("collection.back"))
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(Color.secondary.opacity(0.10)))
            }
            .buttonStyle(.plain)

            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(hex: collection.accentHex).opacity(0.95),
                                                  Color(hex: collection.accentHex).opacity(0.55)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: collection.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 7) {
                    Text(L(collection.titleKey))
                        .font(.system(size: 18, weight: .bold))
                    DifficultyBadge(tier: collection.difficultyTier)
                }
                Text(L(collection.subtitleKey))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: onClose) {
                Text(L("action.close"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.secondary.opacity(0.10)))
            }
            .buttonStyle(.plain)
        }
    }

    private var progressCard: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(L("collection.progress"))
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Text(LF("collection.cleared", progress.cleared, progress.total))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.16))
                        Capsule()
                            .fill(Color(hex: collection.accentHex))
                            .frame(width: max(0, geo.size.width * progress.xp))
                    }
                }
                .frame(height: 7)
            }

            metric("crown.fill", "\(progress.crowns)/\(progress.crownTarget)",
                   L("collection.crowns"))
            metric("star.fill", "\(progress.stars)/\(progress.starTarget)",
                   L("collection.stars"))
            metric("percent", "\(Int((progress.xp * 100).rounded()))",
                   L("collection.xp"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.16), lineWidth: 1)
                )
        )
    }

    private func metric(_ symbol: String, _ value: String, _ title: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(hex: "#C9A227"))
                Text(value)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
            }
            Text(title)
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        }
        .frame(width: 78)
    }

    private var challengeList: some View {
        VStack(spacing: 6) {
            ForEach(collection.challenges) { challenge in
                challengeRow(challenge)
            }
        }
    }

    private func challengeRow(_ challenge: CollectionChallengeDef) -> some View {
        let result = controller.collectionResult(challengeID: challenge.id)
        let active = controller.isActiveCollection(challengeID: challenge.id)
        let met = result?.met ?? [false, false, false]

        return HStack(spacing: 10) {
            Text("#\(challenge.number)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(L(challenge.kind.titleKey))
                        .font(.system(size: 12, weight: .semibold))
                    Text(L(challenge.ruleKey))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    DifficultyBadge(tier: challenge.tier, compact: true)
                    if let result, let badge = result.badgeKind, badge != .cleared {
                        ChallengeStatusBadge(kind: badge, compact: true)
                    }
                    if active {
                        Text(L("daily.inprogress"))
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Palette.chromeLine)
                    }
                }
                HStack(spacing: 5) {
                    ForEach(Array(challenge.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < met.count && met[index])
                    }
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < (result?.stars ?? 0) ? "star.fill" : "star")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(index < (result?.stars ?? 0)
                                         ? Color(hex: "#D9A33A")
                                         : Color.secondary.opacity(0.30))
                }
            }

            Image(systemName: (result?.outcome == .won) ? "crown.fill" : "crown")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle((result?.outcome == .won)
                                 ? Color(hex: "#C9A227")
                                 : Color.secondary.opacity(0.30))
                .frame(width: 18)

            Button {
                controller.startCollectionChallenge(id: challenge.id)
            } label: {
                Text(result == nil ? L("action.play") : L("action.replay"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ink(onHex: collection.accentHex))
                    .padding(.horizontal, 12)
                    .frame(height: 24)
                    .background(Capsule().fill(Color(hex: collection.accentHex).opacity(0.95)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(active ? Color(hex: collection.accentHex).opacity(0.65)
                                       : Color.secondary.opacity(0.14),
                                lineWidth: active ? 1.5 : 1)
                )
        )
        .overlay(alignment: .leading) {
            if let result, let badge = result.badgeKind, badge != .cleared {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(badge.color)
                    .frame(width: 3)
                    .padding(.vertical, 7)
                    .padding(.leading, 2)
            }
        }
    }

    private func goalChip(_ goal: DailyGoal, met: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: met ? "star.fill" : "star")
                .font(.system(size: 7, weight: .semibold))
            Text(goal.shortLabel)
                .font(.system(size: 9))
                .lineLimit(1)
        }
        .foregroundStyle(met ? Color(hex: "#A67C12") : Color.secondary)
        .padding(.horizontal, 6)
        .frame(height: 17)
        .background(Capsule().fill(met
                                   ? Color(hex: "#D9A33A").opacity(0.16)
                                   : Color.secondary.opacity(0.08)))
    }
}
