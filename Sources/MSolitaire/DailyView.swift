// DailyView.swift — 오늘의 도전 5판·오늘의 이벤트·최근 7일 기록.

import SwiftUI
import MSolitaireKit

struct DailyView: View {
    @ObservedObject var controller: GameController
    @Environment(\.dismiss) private var dismiss

    private let gold = Color(hex: "#B8860B")

    private var day: String { controller.today }
    private var event: DailyEvent { DailyEvent.make(day: day) }

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 14) {
                eventCard
                HStack(alignment: .firstTextBaseline) {
                    Text(L("daily.games").uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(L("daily.attempts.note"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 8) {
                    ForEach(GameKind.allCases, id: \.self) { kind in
                        gameRow(kind)
                    }
                }
                Text(L("daily.practice.note"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .frame(width: 760, height: 660)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: 머리말

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("daily.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(DailyClock.display(day: day))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(gold)
                Text("\(controller.dailyStarsToday)/\(controller.dailyStarsPossible)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(L("daily.stars.today"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(gold.opacity(0.12)))

            if controller.dailyStreak > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                    Text(LF("daily.streak", controller.dailyStreak))
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(Color.orange.opacity(0.10)))
            }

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
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    // MARK: 오늘의 이벤트

    private var eventCard: some View {
        let result = controller.dailyState.eventResult(day: day)
        let met = result?.met ?? [false, false, false]

        return HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(hex: "#D9A33A"), Color(hex: "#8C5A12")],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L(event.titleKey))
                        .font(.system(size: 16, weight: .bold))
                    Text(L(event.kind.titleKey))
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .frame(height: 17)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        .foregroundStyle(.secondary)
                    if result != nil {
                        statusChip(result)
                    }
                }

                Text(L(event.ruleKey))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(Array(event.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < met.count && met[index])
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 7) {
                stars(result?.stars ?? 0)
                Text(L("event.badge"))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                playButton(title: result == nil ? L("action.play") : L("action.practice"),
                           tint: Color(hex: "#8C5A12"), ink: .white) {
                    controller.startEvent(day: day)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [gold.opacity(0.14), gold.opacity(0.04)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(gold.opacity(0.35), lineWidth: 1)
                )
        )
    }

    // MARK: 게임별 도전

    private func gameRow(_ kind: GameKind) -> some View {
        let challenge = controller.dailyChallenge(kind: kind)
        let result = controller.dailyState.dailyResult(day: day, kind: kind)
        let met = result?.met ?? [false, false, false]
        let streak = controller.dailyState.displayStreak(kind: kind, today: day)
        let active = controller.isActiveDaily(kind: kind, day: day)

        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(L(kind.titleKey))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L(kind.subtitleKey))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    if active {
                        Text(L("daily.inprogress"))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.chromeLine)
                    }
                    if streak > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8))
                            Text(LF("daily.streak.short", streak))
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(challenge.goals.enumerated()), id: \.offset) { index, goal in
                        goalChip(goal, met: index < met.count && met[index])
                    }
                }
            }

            Spacer(minLength: 6)

            miniCalendar(kind: kind)

            VStack(alignment: .trailing, spacing: 5) {
                HStack(spacing: 6) {
                    if let result {
                        statusChip(result)
                    } else {
                        Text(L("daily.result.none"))
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    stars(result?.stars ?? 0)
                }
                playButton(title: result == nil ? L("action.play") : L("action.practice"),
                           tint: Palette.chromeLine, ink: Palette.darkInk) {
                    controller.startDaily(kind: kind, day: day)
                }
            }
            .frame(width: 148, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(active ? Palette.chromeLine.opacity(0.6)
                                       : Color.secondary.opacity(0.16),
                                lineWidth: active ? 1.5 : 1)
                )
        )
    }

    // MARK: 조각

    private func goalChip(_ goal: DailyGoal, met: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: met ? "star.fill" : "star")
                .font(.system(size: 8, weight: .semibold))
            Text(goal.shortLabel)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(met ? gold : Color.secondary)
        .padding(.horizontal, 7)
        .frame(height: 19)
        .background(Capsule().fill(met ? gold.opacity(0.14) : Color.secondary.opacity(0.08)))
    }

    private func stars(_ count: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < count ? "star.fill" : "star")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(index < count ? gold : Color.secondary.opacity(0.35))
            }
        }
    }

    private func statusChip(_ result: DailyResult?) -> some View {
        let text: String
        let color: Color
        switch result?.outcome {
        case .won:
            text = L("daily.result.won"); color = Color(hex: "#2E7D4F")
        case .lost:
            text = L("daily.result.lost"); color = Palette.danger
        case .abandoned:
            text = L("daily.result.abandoned"); color = .secondary
        case nil:
            text = L("daily.result.none"); color = .secondary
        }
        return Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(Capsule().fill(color.opacity(0.10)))
    }

    private func playButton(title: String, tint: Color, ink: Color,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ink)
                .padding(.horizontal, 12)
                .frame(height: 24)
                .background(Capsule().fill(tint.opacity(0.95)))
        }
        .buttonStyle(.plain)
    }

    private func miniCalendar(kind: GameKind) -> some View {
        let days = controller.dailyState.recent(kind: kind, days: 7,
                                                endingOn: day)
        return HStack(spacing: 3) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, entry in
                RoundedRectangle(cornerRadius: 2)
                    .fill(dayColor(entry.result))
                    .frame(width: 9, height: 18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.secondary.opacity(0.22), lineWidth: 0.5)
                    )
                    .help("\(entry.day) · \(entry.result?.stars ?? 0)")
            }
        }
    }

    private func dayColor(_ result: DailyResult?) -> Color {
        guard let result else { return Color.secondary.opacity(0.10) }
        switch result.stars {
        case 3: return gold
        case 2: return gold.opacity(0.62)
        case 1: return gold.opacity(0.34)
        default: return Color.secondary.opacity(0.32)
        }
    }
}
