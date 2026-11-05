// DifficultyBadge.swift — 컬렉션·일일 도전·이벤트에 공통으로 쓰는 난이도 배지.

import SwiftUI

enum ChallengeDifficulty {
    /// 표시 범위를 0…3으로 고정한다.
    static func tier(_ raw: Int) -> Int { min(3, max(0, raw)) }

    static func titleKey(_ raw: Int) -> String {
        "collection.difficulty.\(tier(raw))"
    }

    static func color(_ raw: Int) -> Color {
        switch tier(raw) {
        case 0: return Color(hex: "#2E8B57")
        case 1: return Color(hex: "#2E6FA8")
        case 2: return Color(hex: "#C07A12")
        default: return Color(hex: "#B23A3A")
        }
    }
}

struct DifficultyBadge: View {
    let tier: Int
    /// 컬렉션 표지처럼 색 위에 올릴 때는 흰색 글자+검은 반투명 배경을 쓴다.
    var onDark = false
    var compact = false

    private var level: Int { ChallengeDifficulty.tier(tier) }
    private var color: Color { ChallengeDifficulty.color(level) }
    private var title: String { L(ChallengeDifficulty.titleKey(level)) }

    var body: some View {
        HStack(spacing: 3) {
            meter
            Text(title)
        }
        .font(.system(size: compact ? 8 : 9, weight: .semibold))
        .foregroundStyle(onDark ? Color.white : color)
        .padding(.horizontal, compact ? 5 : 6)
        .frame(height: compact ? 14 : 16)
        .background(Capsule().fill(onDark ? Color.black.opacity(0.32)
                                         : color.opacity(0.13)))
        .overlay(
            Capsule().stroke(onDark ? Color.white.opacity(0.28)
                                    : color.opacity(0.28),
                             lineWidth: 0.5)
        )
        .help(LF("difficulty.help", title))
        .accessibilityLabel(LF("difficulty.help", title))
    }

    /// 1~4칸 막대로 난이도를 한눈에 보여 준다.
    private var meter: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 0.5)
                    .fill(index <= level
                          ? (onDark ? Color.white : color)
                          : (onDark ? Color.white.opacity(0.30) : color.opacity(0.26)))
                    .frame(width: 2, height: CGFloat(3 + Double(index) * 1.5))
            }
        }
        .frame(height: 8, alignment: .bottom)
    }
}
