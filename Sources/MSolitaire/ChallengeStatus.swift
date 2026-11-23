// ChallengeStatus.swift — 도전 목록이 같은 말투로 성공·실패·부분 달성을 보여 주게 한다.

import SwiftUI

enum ChallengeBadgeKind: Equatable, Sendable {
    case failed
    case partial
    case cleared
    case inProgress

    var titleKey: String {
        switch self {
        case .failed: return "challenge.status.failed"
        case .partial: return "challenge.status.partial"
        case .cleared: return "challenge.status.cleared"
        case .inProgress: return "challenge.status.inProgress"
        }
    }

    var icon: String {
        switch self {
        case .failed: return "xmark"
        case .partial: return "star.leadinghalf.filled"
        case .cleared: return "checkmark"
        case .inProgress: return "ellipsis"
        }
    }

    var color: Color {
        switch self {
        case .failed: return Palette.danger
        case .partial: return Color(hex: "#A67C12")
        case .cleared: return Color(hex: "#2E7D4F")
        case .inProgress: return Palette.chromeLine
        }
    }
}

struct ChallengeStatusBadge: View {
    let kind: ChallengeBadgeKind
    var compact = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: kind.icon)
                .font(.system(size: compact ? 7 : 8, weight: .bold))
            Text(L(kind.titleKey))
                .font(.system(size: compact ? 8 : 9, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(kind.color)
        .padding(.horizontal, compact ? 4 : 6)
        .frame(height: compact ? 15 : 17)
        .background(Capsule().fill(kind.color.opacity(0.11)))
        .accessibilityLabel(L(kind.titleKey))
    }
}

extension DailyResult {
    /// 목표 3개를 모두 채웠는지.
    var fullyMet: Bool { met.allSatisfy { $0 } }

    /// 기록 하나를 배지로 요약한다. 기록이 없으면 nil.
    var badgeKind: ChallengeBadgeKind? {
        if outcome != .won { return .failed }
        return fullyMet ? .cleared : .partial
    }
}
