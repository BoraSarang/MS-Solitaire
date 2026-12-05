// Card.swift — 카드·무늬·랭크·덱·시드 난수.

import Foundation

public enum Suit: Int, CaseIterable, Codable, Sendable {
    case clubs = 0
    case diamonds = 1
    case hearts = 2
    case spades = 3

    public var isRed: Bool { self == .hearts || self == .diamonds }

    /// 화면 표시용 글자(글꼴에 없는 글자를 피하려고 카드 그림은 도형으로 그린다).
    public var symbol: String {
        switch self {
        case .clubs: return "♣"
        case .diamonds: return "♦"
        case .hearts: return "♥"
        case .spades: return "♠"
        }
    }
}

public enum Rank: Int, CaseIterable, Codable, Sendable, Comparable {
    case ace = 1
    case two, three, four, five, six, seven, eight, nine, ten
    case jack = 11
    case queen = 12
    case king = 13

    public var label: String {
        switch self {
        case .ace: return "A"
        case .jack: return "J"
        case .queen: return "Q"
        case .king: return "K"
        default: return String(rawValue)
        }
    }

    /// 파이러미드 점수(합 13).
    public var value13: Int { rawValue }

    public static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct Card: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let suit: Suit
    public let rank: Rank
    public var isFaceUp: Bool

    public init(id: Int, suit: Suit, rank: Rank, isFaceUp: Bool = true) {
        self.id = id
        self.suit = suit
        self.rank = rank
        self.isFaceUp = isFaceUp
    }

    public var isRed: Bool { suit.isRed }
}

// MARK: - 시드 난수 (같은 판 번호 재현)

/// SplitMix64. 시드가 같으면 배분이 같다.
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
    }

    public mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public enum Deck {
    /// 일반 덱. `copies` 만큼 같은 카드를 반복하되 id는 고유하다.
    public static func make(copies: Int = 1, suits: [Suit] = Suit.allCases) -> [Card] {
        var cards: [Card] = []
        var id = 0
        for _ in 0..<max(1, copies) {
            for suit in suits {
                for rank in Rank.allCases {
                    cards.append(Card(id: id, suit: suit, rank: rank))
                    id += 1
                }
            }
        }
        return cards
    }

    /// 스파이더: 무늬 수(1·2·4)에 맞춰 104장을 만든다.
    public static func spider(suits count: Int) -> [Card] {
        let selected: [Suit]
        switch count {
        case 1: selected = [.spades]
        case 2: selected = [.spades, .hearts]
        default: selected = Suit.allCases
        }
        let copies = 8 / selected.count
        return make(copies: copies, suits: selected)
    }

    public static func shuffled(_ cards: [Card], seed: UInt64) -> [Card] {
        var rng = SeededRandom(seed: seed)
        return cards.shuffled(using: &rng)
    }
}

// MARK: - 게임 종류·옵션

public enum GameKind: String, CaseIterable, Codable, Sendable {
    case klondike
    case freeCell
    case spider
    case pyramid
    case triPeaks
    case golf
    case yukon

    /// 로컬라이즈 키.
    public var titleKey: String {
        switch self {
        case .klondike: return "game.klondike"
        case .freeCell: return "game.freecell"
        case .spider: return "game.spider"
        case .pyramid: return "game.pyramid"
        case .triPeaks: return "game.tripeaks"
        case .golf: return "game.golf"
        case .yukon: return "game.yukon"
        }
    }

    public var subtitleKey: String {
        switch self {
        case .klondike: return "game.klondike.sub"
        case .freeCell: return "game.freecell.sub"
        case .spider: return "game.spider.sub"
        case .pyramid: return "game.pyramid.sub"
        case .triPeaks: return "game.tripeaks.sub"
        case .golf: return "game.golf.sub"
        case .yukon: return "game.yukon.sub"
        }
    }
}

public struct GameOptions: Codable, Equatable, Sendable {
    /// 클론다이크: 1 또는 3.
    public var klondikeDraw: Int
    /// 스파이더: 1, 2, 4.
    public var spiderSuits: Int

    public init(klondikeDraw: Int = 1, spiderSuits: Int = 1) {
        self.klondikeDraw = (klondikeDraw == 3) ? 3 : 1
        self.spiderSuits = [1, 2, 4].contains(spiderSuits) ? spiderSuits : 1
    }

    public static let standard = GameOptions()
}
