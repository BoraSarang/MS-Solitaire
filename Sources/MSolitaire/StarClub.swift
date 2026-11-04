// StarClub.swift — 별 클럽 레벨·보상과 배지(업적) 카탈로그.

import Foundation
import MSolitaireKit

// MARK: - 별 클럽

enum StarRewardKind: Equatable, Sendable {
    case table(String)
    case back(String)
    case badge(String)
}

struct StarReward: Equatable, Sendable, Identifiable {
    let level: Int
    let kind: StarRewardKind

    var id: Int { level }

    var titleKey: String {
        switch kind {
        case .table(let key): return tableThemes[key]?.titleKey ?? key
        case .back(let key): return backThemes[key]?.titleKey ?? key
        case .badge(let key): return key
        }
    }

    var detailKey: String {
        switch kind {
        case .table: return "starclub.reward.table"
        case .back: return "starclub.reward.back"
        case .badge: return "starclub.reward.badge"
        }
    }

    var icon: String {
        switch kind {
        case .table: return "square.grid.2x2.fill"
        case .back: return "rectangle.portrait.fill"
        case .badge: return "rosette"
        }
    }
}

enum StarClub {
    static let maxLevel = 20

    /// 레벨 N에 필요한 누적 별. Lv.2=3, Lv.3=9, Lv.4=18 …
    static func threshold(_ level: Int) -> Int {
        guard level > 1 else { return 0 }
        return 3 * (level - 1) * level / 2
    }

    static func level(for stars: Int) -> Int {
        guard stars > 0 else { return 1 }
        var result = 1
        for level in 2...maxLevel where stars >= threshold(level) {
            result = level
        }
        return result
    }

    static func starsIntoLevel(_ stars: Int) -> Int {
        max(0, stars - threshold(level(for: stars)))
    }

    static func levelSpan(_ level: Int) -> Int {
        guard level < maxLevel else { return 1 }
        return max(1, threshold(level + 1) - threshold(level))
    }

    static func progress(_ stars: Int) -> Double {
        let level = level(for: stars)
        guard level < maxLevel else { return 1 }
        return min(1, Double(starsIntoLevel(stars)) / Double(levelSpan(level)))
    }

    static func starsToNext(_ stars: Int) -> Int {
        let level = level(for: stars)
        guard level < maxLevel else { return 0 }
        return max(0, threshold(level + 1) - stars)
    }

    static let rewards: [StarReward] = [
        StarReward(level: 1, kind: .badge("club.badge.rookie")),
        StarReward(level: 2, kind: .table("wine")),
        StarReward(level: 3, kind: .back("chevron")),
        StarReward(level: 4, kind: .table("ocean")),
        StarReward(level: 5, kind: .back("stars")),
        StarReward(level: 6, kind: .table("plum")),
        StarReward(level: 7, kind: .back("waves")),
        StarReward(level: 8, kind: .badge("club.badge.bronze")),
        StarReward(level: 10, kind: .badge("club.badge.silver")),
        StarReward(level: 12, kind: .badge("club.badge.gold")),
        StarReward(level: 15, kind: .badge("club.badge.master")),
        StarReward(level: 20, kind: .badge("club.badge.legend")),
    ]

    static func titleKey(for level: Int) -> String {
        rewards.last { $0.level <= level }?.titleKey ?? "club.badge.rookie"
    }

    static func nextReward(after stars: Int) -> StarReward? {
        let level = level(for: stars)
        return rewards.first { $0.level > level }
    }

    static func requiredLevel(forTable key: String) -> Int {
        for reward in rewards {
            if case .table(let table) = reward.kind, table == key { return reward.level }
        }
        return 1
    }

    static func requiredLevel(forBack key: String) -> Int {
        for reward in rewards {
            if case .back(let back) = reward.kind, back == key { return reward.level }
        }
        return 1
    }
}

// MARK: - 배지(업적)

enum AchievementCategory: String, CaseIterable, Sendable {
    case win
    case daily
    case event
    case skill

    var titleKey: String { "badge.cat.\(rawValue)" }
}

enum AchievementID: String, CaseIterable, Sendable {
    case winKlondike = "win.klondike"
    case winFreeCell = "win.freecell"
    case winSpider = "win.spider"
    case winPyramid = "win.pyramid"
    case winTriPeaks = "win.tripeaks"
    case wins10 = "wins.10"
    case wins50 = "wins.50"
    case wins100 = "wins.100"
    case winAll = "win.all"
    case dailyFirst = "daily.first"
    case dailyWin = "daily.win"
    case dailyStreak3 = "daily.streak3"
    case dailyStreak7 = "daily.streak7"
    case eventFirst = "event.first"
    case eventBadge5 = "event.badge5"
    case cleanFirst = "clean.first"
    case clean10 = "clean.10"
    case speed2Min = "speed.2min"

    var titleKey: String { "badge.\(rawValue).title" }
    var detailKey: String { "badge.\(rawValue).detail" }

    var category: AchievementCategory {
        switch self {
        case .winKlondike, .winFreeCell, .winSpider, .winPyramid, .winTriPeaks,
             .wins10, .wins50, .wins100, .winAll:
            return .win
        case .dailyFirst, .dailyWin, .dailyStreak3, .dailyStreak7:
            return .daily
        case .eventFirst, .eventBadge5:
            return .event
        case .cleanFirst, .clean10, .speed2Min:
            return .skill
        }
    }

    var target: Int {
        switch self {
        case .wins10: return 10
        case .wins50: return 50
        case .wins100: return 100
        case .winAll: return 5
        case .dailyStreak3: return 3
        case .dailyStreak7: return 7
        case .eventBadge5: return 5
        case .clean10: return 10
        default: return 1
        }
    }

    var icon: String {
        switch self {
        case .winKlondike: return "suit.spade.fill"
        case .winFreeCell: return "square.grid.2x2.fill"
        case .winSpider: return "circle.hexagongrid.fill"
        case .winPyramid: return "triangle.fill"
        case .winTriPeaks: return "mountain.2.fill"
        case .wins10: return "rosette"
        case .wins50: return "medal.fill"
        case .wins100: return "trophy.fill"
        case .winAll: return "crown.fill"
        case .dailyFirst: return "calendar"
        case .dailyWin: return "calendar.badge.checkmark"
        case .dailyStreak3: return "flame.fill"
        case .dailyStreak7: return "flame.circle.fill"
        case .eventFirst: return "sparkles"
        case .eventBadge5: return "rosette"
        case .cleanFirst: return "hand.raised.fill"
        case .clean10: return "checkmark.shield.fill"
        case .speed2Min: return "bolt.fill"
        }
    }
}

struct AchievementState: Codable, Equatable, Sendable {
    /// 실행 취소 없이 이긴 횟수. 나머지 업적은 stats/daily에서 계산한다.
    var cleanWins: Int = 0

    init() {}

    private enum CodingKeys: String, CodingKey {
        case cleanWins
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cleanWins = try container.decodeIfPresent(Int.self, forKey: .cleanWins) ?? 0
    }
}

struct AchievementStatus: Identifiable, Equatable, Sendable {
    let id: String
    let titleKey: String
    let detailKey: String
    let icon: String
    let category: AchievementCategory
    let progress: Int
    let target: Int

    var unlocked: Bool { progress >= target }
    var clampedProgress: Int { min(progress, target) }
    var fraction: Double {
        target > 0 ? min(1, Double(progress) / Double(target)) : 1
    }
}

enum AchievementCatalog {
    static func statuses(stats: Stats, daily: DailyState,
                         achievements: AchievementState) -> [AchievementStatus] {
        AchievementID.allCases.map { id in
            AchievementStatus(id: id.rawValue,
                              titleKey: id.titleKey,
                              detailKey: id.detailKey,
                              icon: id.icon,
                              category: id.category,
                              progress: progress(for: id, stats: stats,
                                                 daily: daily,
                                                 achievements: achievements),
                              target: id.target)
        }
    }

    static func status(id: String, stats: Stats, daily: DailyState,
                       achievements: AchievementState) -> AchievementStatus? {
        statuses(stats: stats, daily: daily, achievements: achievements)
            .first { $0.id == id }
    }

    private static func progress(for id: AchievementID, stats: Stats,
                                 daily: DailyState,
                                 achievements: AchievementState) -> Int {
        switch id {
        case .winKlondike: return stats.stat(.klondike).won
        case .winFreeCell: return stats.stat(.freeCell).won
        case .winSpider: return stats.stat(.spider).won
        case .winPyramid: return stats.stat(.pyramid).won
        case .winTriPeaks: return stats.stat(.triPeaks).won
        case .wins10, .wins50, .wins100:
            return stats.games.values.reduce(0) { $0 + $1.won }
        case .winAll:
            return GameKind.allCases.filter { stats.stat($0).won > 0 }.count
        case .dailyFirst:
            return daily.dailyResultsCount
        case .dailyWin:
            return daily.dailyWinsCount
        case .dailyStreak3, .dailyStreak7:
            return daily.bestStreakAny()
        case .eventFirst:
            return daily.eventResultsCount
        case .eventBadge5:
            return daily.eventBadgeCount
        case .cleanFirst, .clean10:
            return achievements.cleanWins
        case .speed2Min:
            return stats.games.values.contains {
                $0.bestTime > 0 && $0.bestTime <= 120
            } ? 1 : 0
        }
    }
}
