// RetryView.swift — 여정의 다섯 번째 탭. 도전했지만 해결하지 못한 항목만 모은다.

import SwiftUI
import MSolitaireKit

// MARK: - 스냅숏 렌더

/// `ImageRenderer`는 `ScrollView` 내용을 그리지 못한다. 참고 PNG를 만들 때만
/// 스크롤 없이 전체 목록을 그리고, 시트 높이도 목록에 맞춰 늘린다.
private struct SnapshotRenderKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var snapshotRender: Bool {
        get { self[SnapshotRenderKey.self] }
        set { self[SnapshotRenderKey.self] = newValue }
    }
}

// MARK: - 필터

enum RetryModeFilter: String, CaseIterable, Identifiable {
    case all
    case daily
    case collections
    case puzzles
    case weekly

    var id: String { rawValue }
    var titleKey: String { "retry.filter.\(rawValue)" }

    func matches(_ item: RetryItem) -> Bool {
        switch self {
        case .all: return true
        case .daily: return item.mode == .daily || item.mode == .event
        case .collections: return item.mode == .collection
        case .puzzles: return item.mode == .puzzle
        case .weekly: return item.mode == .weekly
        }
    }
}

enum RetryStatusFilter: String, CaseIterable, Identifiable {
    case all
    case failed
    case partial

    var id: String { rawValue }
    var titleKey: String { "retry.filter.\(rawValue)" }

    func matches(_ item: RetryItem) -> Bool {
        switch self {
        case .all: return true
        case .failed: return item.status == .failed
        case .partial: return item.status == .partial
        }
    }
}

// MARK: - 탭 내용

struct RetryBoard: View {
    @ObservedObject var controller: GameController

    @Environment(\.snapshotRender) private var snapshotRender

    @State private var modeFilter: RetryModeFilter = .all
    @State private var statusFilter: RetryStatusFilter = .failed
    @State private var pending: RetryItem?
    @State private var showConfirm = false

    private let gold = Color(hex: "#B8860B")

    private struct Section: Identifiable {
        let group: RetryGroup
        let rows: [RetryItem]
        var id: String { group.id }
    }

    /// 미해결 수는 기록을 바꿀 수 있는 항목만 센다.
    private func failedCount(_ items: [RetryItem]) -> Int {
        items.filter { $0.status == .failed && !$0.expired && !$0.isPracticeOnly }.count
    }
    private func partialCount(_ items: [RetryItem]) -> Int {
        items.filter { $0.status == .partial && !$0.expired && !$0.isPracticeOnly }.count
    }
    private func practiceCount(_ items: [RetryItem]) -> Int {
        items.filter { $0.isPracticeOnly && !$0.expired }.count
    }
    private func expiredCount(_ items: [RetryItem]) -> Int {
        items.filter { $0.expired }.count
    }
    /// 연습 항목은 상태 필터와 상관없이 항상 보여 준다.
    private func visibleItems(_ items: [RetryItem]) -> [RetryItem] {
        items.filter {
            modeFilter.matches($0)
                && ($0.isPracticeOnly || statusFilter.matches($0))
        }
    }
    private func grouped(_ items: [RetryItem]) -> [Section] {
        RetryGroup.allCases.compactMap { group in
            let rows = items.filter { $0.group == group }
            return rows.isEmpty ? nil : Section(group: group, rows: rows)
        }
    }

    var body: some View {
        let items = controller.retryItems
        let filtered = visibleItems(items)
        VStack(alignment: .leading, spacing: 10) {
            headerCard(items)
            filterRows(items)
            Divider()
            if filtered.isEmpty {
                emptyState(items)
            } else if snapshotRender {
                listContent(filtered, lazy: false)
            } else {
                ScrollView {
                    listContent(filtered, lazy: true)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(L(confirmTitleKey), isPresented: $showConfirm) {
            Button(L("action.cancel"), role: .cancel) { pending = nil }
            Button(L(confirmButtonKey), role: .destructive) {
                if let item = pending {
                    pending = nil
                    controller.performRetry(item)
                }
            }
        } message: {
            Text(L(confirmBodyKey))
        }
    }

    private var confirmTitleKey: String {
        controller.activeChallenge != nil ? "retry.confirm.active.title"
                                           : "retry.confirm.weekly.title"
    }

    private var confirmButtonKey: String {
        controller.activeChallenge != nil ? "retry.confirm.start"
                                           : "retry.action.weeklyRestart"
    }

    private var confirmBodyKey: String {
        let active = controller.activeChallenge != nil
        let weekly = pending?.action == .weeklyRestart
        if active && weekly { return "retry.confirm.activeWeekly.body" }
        if active { return "retry.confirm.active.body" }
        return "retry.confirm.weekly.body"
    }

    // MARK: 머리말

    private func headerCard(_ items: [RetryItem]) -> some View {
        let failed = failedCount(items)
        let partial = partialCount(items)
        let practice = practiceCount(items)
        let expired = expiredCount(items)
        return HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "#B0563E"),
                                                  Color(hex: "#5A2418")],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.94))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(L("retry.title"))
                        .font(.system(size: 16, weight: .bold))
                    Text(LF("retry.count", failed + partial))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#B0563E"))
                        .padding(.horizontal, 6)
                        .frame(height: 17)
                        .background(Capsule().fill(Color(hex: "#B0563E").opacity(0.13)))
                    countChip("retry.status.failed", count: failed,
                              color: Palette.danger)
                    countChip("retry.status.partial", count: partial,
                              color: Color(hex: "#A67C12"))
                    if practice > 0 {
                        countChip("retry.status.practice", count: practice,
                                  color: gold)
                    }
                    if expired > 0 {
                        countChip("retry.action.expired", count: expired,
                                  color: .secondary)
                    }
                }
                Text(L("retry.subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Color(hex: "#B0563E").opacity(0.13),
                                              Color(hex: "#B0563E").opacity(0.04)],
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(hex: "#B0563E").opacity(0.32), lineWidth: 1))
        )
    }

    private func countChip(_ key: String, count: Int, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text("\(count)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
            Text(L(key))
                .font(.system(size: 8))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .frame(height: 16)
        .background(Capsule().fill(color.opacity(0.09)))
    }

    // MARK: 필터

    private func filterRows(_ items: [RetryItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(RetryModeFilter.allCases) { filter in
                    filterChip(L(filter.titleKey),
                               count: items.filter(filter.matches).count,
                               selected: modeFilter == filter) {
                        modeFilter = filter
                    }
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 5) {
                ForEach(RetryStatusFilter.allCases) { filter in
                    filterChip(L(filter.titleKey),
                               count: items.filter {
                                   !$0.isPracticeOnly && filter.matches($0)
                               }.count,
                               selected: statusFilter == filter,
                               color: filter == .failed ? Palette.danger
                                      : (filter == .partial ? Color(hex: "#A67C12")
                                                            : Palette.chromeLine)) {
                        statusFilter = filter
                    }
                }
                Spacer(minLength: 0)
                Text(L("retry.sort.note"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func filterChip(_ title: String, count: Int, selected: Bool,
                            color: Color = Palette.chromeLine,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                Text("\(count)")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(selected ? Palette.darkInk.opacity(0.7) : .secondary)
            }
            .foregroundStyle(selected ? Palette.darkInk : Color.secondary)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(
                Capsule().fill(selected ? color.opacity(0.85)
                                        : Color.secondary.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 목록

    private func listContent(_ items: [RetryItem], lazy: Bool) -> some View {
        let sections = grouped(items)
        return Group {
            if lazy {
                LazyVStack(alignment: .leading, spacing: 5) {
                    sectionRows(sections)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    sectionRows(sections)
                }
            }
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func sectionRows(_ sections: [Section]) -> some View {
        ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
            groupHeader(section.group, count: section.rows.count)
                .padding(.top, index == 0 ? 0 : 7)
            ForEach(section.rows) { item in
                RetryRow(item: item) {
                    start(item)
                }
            }
        }
    }

    private func groupHeader(_ group: RetryGroup, count: Int) -> some View {
        HStack(spacing: 5) {
            Text(L(group.titleKey))
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(group == .expired ? .secondary : Color.primary)
            Text("\(count)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
            if group == .todayPractice {
                Text(L("retry.practice.note"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            } else if group == .ready {
                Text(L("retry.ready.note"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func emptyState(_ items: [RetryItem]) -> some View {
        let nothingLeft = items.isEmpty
        return VStack(spacing: 7) {
            Image(systemName: nothingLeft ? "checkmark.seal.fill" : "line.3.horizontal.decrease.circle")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(nothingLeft ? Color(hex: "#2E7D4F") : Color.secondary)
            Text(L(nothingLeft ? "retry.empty" : "retry.empty.filter"))
                .font(.system(size: 14, weight: .semibold))
            Text(L(nothingLeft ? "retry.empty.detail" : "retry.empty.filter.detail"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 실행

    private func start(_ item: RetryItem) {
        guard item.isActionable else { return }
        if controller.isActive(item) {
            controller.showJourney = false
            return
        }
        if controller.activeChallenge != nil || item.action == .weeklyRestart {
            pending = item
            showConfirm = true
            return
        }
        controller.performRetry(item)
    }
}

// MARK: - 행

struct RetryRow: View {
    let item: RetryItem
    let onStart: () -> Void

    private let gold = Color(hex: "#B8860B")

    var body: some View {
        HStack(spacing: 10) {
            icon

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    badge
                    if item.expired {
                        Text(L("retry.action.expired"))
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .frame(height: 15)
                            .background(Capsule().fill(Color.secondary.opacity(0.12)))
                    }
                }

                HStack(spacing: 5) {
                    Text(item.context)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    ForEach(Array(item.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < item.met.count && item.met[index])
                    }
                }
            }

            Spacer(minLength: 4)

            stars

            actionButton
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .stroke(item.expired ? Color.secondary.opacity(0.12)
                                         : item.status == .failed
                                            ? Palette.danger.opacity(0.22)
                                            : Color(hex: "#A67C12").opacity(0.22),
                            lineWidth: 1))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(stripeColor)
                .frame(width: 3)
                .padding(.vertical, 5)
                .padding(.leading, 3)
        }
        .opacity(item.expired ? 0.72 : 1)
    }

    private var stripeColor: Color {
        if item.expired { return Color.secondary.opacity(0.35) }
        return item.status == .failed ? Palette.danger : Color(hex: "#A67C12")
    }

    private var badge: some View {
        Text(L(item.statusKey))
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(stripeColor)
            .padding(.horizontal, 5)
            .frame(height: 15)
            .background(Capsule().fill(stripeColor.opacity(0.11)))
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(iconColor.opacity(0.14))
            Image(systemName: iconSymbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(iconColor)
        }
        .frame(width: 28, height: 28)
    }

    private var iconSymbol: String {
        switch item.mode {
        case .daily: return "suit.spade.fill"
        case .event: return "sparkles"
        case .collection: return "square.stack.3d.up"
        case .weekly: return "flag.2.crossed"
        case .puzzle: return "puzzlepiece.extension"
        }
    }

    private var iconColor: Color {
        switch item.mode {
        case .daily: return Palette.chromeLine
        case .event: return gold
        case .collection: return Color(hex: "#C9A227")
        case .weekly: return Color(hex: "#3D6B9E")
        case .puzzle: return Color(hex: "#5E4A8C")
        }
    }

    private func goalChip(_ goal: DailyGoal, met: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 7, weight: .semibold))
            Text(goal.shortLabel)
                .font(.system(size: 8, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(met ? Color(hex: "#2E7D4F") : Color.secondary)
        .padding(.horizontal, 5)
        .frame(height: 15)
        .background(Capsule().fill((met ? Color(hex: "#2E7D4F")
                                        : Color.secondary).opacity(0.08)))
    }

    private var stars: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < item.stars ? "star.fill" : "star")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(index < item.stars ? gold
                                                        : Color.secondary.opacity(0.30))
            }
        }
        .frame(width: 34, alignment: .trailing)
    }

    private var actionButton: some View {
        Button(action: onStart) {
            Text(L(actionTitleKey))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(item.isActionable ? Color.ink(onHex: actionHex)
                                                   : Color.secondary)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(Capsule().fill(item.isActionable
                                           ? Color(hex: actionHex).opacity(0.95)
                                           : Color.secondary.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .disabled(!item.isActionable)
        .help(L(actionHelpKey))
    }

    private var actionTitleKey: String {
        switch item.action {
        case .practice: return "retry.action.practice"
        case .retry: return "retry.action.retry"
        case .weeklyRestart: return "retry.action.weeklyRestart"
        case .expired: return "retry.action.expired"
        }
    }

    private var actionHelpKey: String {
        switch item.action {
        case .practice: return "retry.locked.record"
        case .retry: return "retry.help.retry"
        case .weeklyRestart: return "retry.help.weekly"
        case .expired: return "retry.expired.help"
        }
    }

    private var actionHex: String {
        switch item.action {
        case .practice: return "#B8860B"
        case .retry: return "#2E7D4F"
        case .weeklyRestart: return "#B0563E"
        case .expired: return "#8A8A8A"
        }
    }
}
