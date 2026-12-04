// Climb.swift — 무한 등반: 5게임 릴레이, 목숨 3, 단계 예산, 유물, 랩·점수 기록.
//
// 한 런은 목숨이 0이 될 때까지 이어진다. 단계를 이기면 다음 게임으로 넘어가고,
// 5승마다 랩이 올라 난이도가 오른다. 보상은 외형뿐이라 오래 해도 손해가 없다.
// 모든 단계는 런 시드 + 랩·단계·시도 횟수로 고정되어 같은 판이 재현된다.

import Foundation
import MSolitaireKit

// MARK: - 유물

/// 등반에서만 쓰는 유물. 같은 유물을 다시 고르면 효과가 누적되지만 상한이 있다.
enum ClimbRelic: String, CaseIterable, Codable, Sendable {
    case lantern
    case compass
    case charm
    case crown
    case coin
    case mirror

    var titleKey: String { "climb.relic.\(rawValue).title" }
    var detailKey: String { "climb.relic.\(rawValue).detail" }
    var symbol: String {
        switch self {
        case .lantern: return "lightbulb.fill"
        case .compass: return "arrow.uturn.backward.circle.fill"
        case .charm: return "heart.fill"
        case .crown: return "crown.fill"
        case .coin: return "circlebadge.fill"
        case .mirror: return "rectangle.on.rectangle.angled"
        }
    }
}

enum ClimbRelicEffect {
    static let maxLantern = 2
    static let maxCompass = 3
    static let maxCharm = 2
    static let maxCrown = 5
    static let maxCoin = 5
    static let maxMirror = 3

    static func hintBonus(_ relics: [ClimbRelic]) -> Int {
        min(maxLantern, relics.count { $0 == .lantern })
    }

    static func undoBonus(_ relics: [ClimbRelic]) -> Int {
        min(maxCompass, relics.count { $0 == .compass })
    }

    static func lifeBonus(_ relics: [ClimbRelic]) -> Int {
        min(maxCharm, relics.count { $0 == .charm })
    }

    /// 왕관 하나당 +10%, 최대 +50%.
    static func scoreMultiplier(_ relics: [ClimbRelic]) -> Double {
        1 + 0.1 * Double(min(maxCrown, relics.count { $0 == .crown }))
    }

    /// 단계를 깰 때마다 더해지는 고정 점수. 금화 하나당 20점, 최대 100점.
    static func flatScore(_ relics: [ClimbRelic]) -> Int {
        20 * min(maxCoin, relics.count { $0 == .coin })
    }

    /// 패배 한 번을 목숨 대신 막아 주는 횟수.
    static func mirrorCharges(_ relics: [ClimbRelic]) -> Int {
        min(maxMirror, relics.count { $0 == .mirror })
    }
}

// MARK: - 계획 상수·시드·점수

enum ClimbPlan {
    /// 5게임 릴레이 순서. 랩이 바뀌어도 이 순서를 유지한다.
    static let games: [GameKind] = [.klondike, .freeCell, .spider, .pyramid, .triPeaks]
    static let livesPerRun = 3
    static let undoPerStage = 2
    static let hintPerStage = 1
    static let winsPerLap = 5
    static let offerCount = 3

    static var stageCount: Int { games.count }

    /// 랩은 1부터. 5승마다 하나 오른다.
    static func lap(forWins wins: Int) -> Int {
        max(0, wins) / winsPerLap + 1
    }

    static func stageIndex(forWins wins: Int) -> Int {
        max(0, wins) % stageCount
    }

    static func kind(lap: Int, stage: Int) -> GameKind {
        games[((max(1, lap) - 1) + max(0, stage)) % stageCount]
    }

    /// 랩이 오를수록 클론다이크는 3장, 스파이더는 2→4무늬로 어려워진다.
    static func options(lap: Int, kind: GameKind) -> GameOptions {
        var options = GameOptions.standard
        if kind == .klondike && lap >= 3 {
            options.klondikeDraw = 3
        }
        if kind == .spider {
            if lap >= 5 {
                options.spiderSuits = 4
            } else if lap >= 2 {
                options.spiderSuits = 2
            }
        }
        return options
    }

    /// 런 시드 + 랩·단계·시도로 단계 배분을 고정한다.
    static func seed(runSeed: UInt64, lap: Int, stage: Int, attempt: Int) -> UInt64 {
        var z = runSeed
        z = mix(z ^ (UInt64(bitPattern: Int64(lap)) &* 0x9E37_79B9_7F4A_7C15))
        z = mix(z ^ (UInt64(bitPattern: Int64(stage)) &* 0xC2B2_AE3D_27D4_EB4F))
        z = mix(z ^ (UInt64(bitPattern: Int64(attempt)) &* 0x1656_67B1_9E37_79F9))
        return z == 0 ? 0x5EED_0000_0000_0001 : z
    }

    /// 일일 등반 시드. 날짜 문자열이 같으면 같은 런이 된다.
    static func dailySeed(day: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in "climb:\(day)".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash == 0 ? 0x5EED_0000_0000_0002 : hash
    }

    /// 승리 후 제시할 유물 3개. 같은 유물이 겹치지 않게 뽑는다.
    static func relicOffer(seed: UInt64) -> [ClimbRelic] {
        var rng = SeededRandom(seed: seed)
        var pool = ClimbRelic.allCases
        var picked: [ClimbRelic] = []
        while picked.count < offerCount && !pool.isEmpty {
            let index = Int(rng.next() % UInt64(pool.count))
            picked.append(pool.remove(at: index))
        }
        return picked
    }

    /// 단계 점수. 게임 점수 + 속도·무결점·목숨·랩 보너스에 유물 배수를 곱한다.
    static func stageScore(base: Int, seconds: Int, flawless: Bool, lives: Int,
                           lap: Int, relics: [ClimbRelic]) -> Int {
        let speed: Int
        if seconds <= 180 {
            speed = 60
        } else if seconds <= 300 {
            speed = 30
        } else {
            speed = 0
        }
        let clean = flawless ? 40 : 0
        let life = max(0, lives) * 10
        let lapBonus = max(1, lap) * 50 - 50
        let flat = ClimbRelicEffect.flatScore(relics)
        let raw = max(0, base) + speed + clean + life + lapBonus + flat
        return Int((Double(raw) * ClimbRelicEffect.scoreMultiplier(relics)).rounded())
    }

    private static func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - 런

struct ClimbRun: Codable, Equatable, Sendable {
    var runSeed: UInt64
    /// 일일 등반이면 날짜(`yyyy-MM-dd`), 자유 등반이면 nil.
    var daily: String?
    var lap: Int
    var stage: Int
    var wins: Int
    var lives: Int
    var stageUndo: Int
    var stageHint: Int
    var score: Int
    var relics: [ClimbRelic]
    var paused: Bool
    var active: Bool
    var attempt: Int
    /// 이번 단계에서 실행 취소를 썼는지(무결점 보너스 판정).
    var usedUndo: Bool

    static func make(seed: UInt64, daily: String? = nil) -> ClimbRun {
        ClimbRun(runSeed: seed, daily: daily, lap: 1, stage: 0, wins: 0,
                 lives: ClimbPlan.livesPerRun, stageUndo: ClimbPlan.undoPerStage,
                 stageHint: ClimbPlan.hintPerStage, score: 0, relics: [],
                 paused: false, active: true, attempt: 0, usedUndo: false)
    }

    var kind: GameKind { ClimbPlan.kind(lap: lap, stage: stage) }
    var options: GameOptions { ClimbPlan.options(lap: lap, kind: kind) }
    var seed: UInt64 {
        ClimbPlan.seed(runSeed: runSeed, lap: lap, stage: stage, attempt: attempt)
    }

    var undoBudget: Int { ClimbPlan.undoPerStage + ClimbRelicEffect.undoBonus(relics) }
    var hintBudget: Int { ClimbPlan.hintPerStage + ClimbRelicEffect.hintBonus(relics) }
    var maxLives: Int { ClimbPlan.livesPerRun + ClimbRelicEffect.lifeBonus(relics) }
    var mirrorCharges: Int { ClimbRelicEffect.mirrorCharges(relics) }

    func relicCount(_ relic: ClimbRelic) -> Int {
        relics.count { $0 == relic }
    }

    /// 승리: 점수 누적, 승수 증가, 다음 단계 예산 리셋. 랩은 승수에서 파생된다.
    mutating func applyWin(base: Int, seconds: Int) {
        score += ClimbPlan.stageScore(base: base, seconds: seconds,
                                      flawless: !usedUndo, lives: lives,
                                      lap: lap, relics: relics)
        wins += 1
        lap = ClimbPlan.lap(forWins: wins)
        stage = ClimbPlan.stageIndex(forWins: wins)
        attempt = 0
        usedUndo = false
        stageUndo = undoBudget
        stageHint = hintBudget
        lives = min(maxLives, lives + 1)
    }

    /// 패배: 거울 유물이 있으면 목숨을 지키고, 아니면 목숨을 하나 잃는다.
    /// 같은 단계를 새 시드로 다시 배분한다.
    mutating func applyLoss() {
        if mirrorCharges > 0, let index = relics.firstIndex(of: .mirror) {
            relics.remove(at: index)
        } else {
            lives = max(0, lives - 1)
        }
        attempt += 1
        usedUndo = false
        stageUndo = undoBudget
        stageHint = hintBudget
        if lives <= 0 {
            active = false
            paused = false
        }
    }

    mutating func takeRelic(_ relic: ClimbRelic) {
        relics.append(relic)
        lives = min(maxLives, lives + (relic == .charm ? 1 : 0))
        stageUndo = undoBudget
        stageHint = hintBudget
    }

    mutating func spendUndo() {
        stageUndo = max(0, stageUndo - 1)
        usedUndo = true
    }

    mutating func spendHint() {
        stageHint = max(0, stageHint - 1)
    }
}

// MARK: - 기록·상태

struct ClimbRecord: Codable, Equatable, Sendable {
    var bestScore: Int = 0
    var bestLap: Int = 0
    var bestWins: Int = 0
    var totalRuns: Int = 0
    var totalWins: Int = 0

    mutating func absorb(_ run: ClimbRun) {
        bestScore = max(bestScore, run.score)
        bestLap = max(bestLap, run.lap)
        bestWins = max(bestWins, run.wins)
        totalRuns += 1
        totalWins += run.wins
    }
}

/// 결과 패널에 보여 줄 런 요약. 런이 끝날 때 한 번 만든다.
struct ClimbSummary: Codable, Equatable, Sendable {
    var score: Int
    var lap: Int
    var wins: Int
    var daily: String?
    var newBestScore: Bool
    var newBestLap: Bool
    var newBestWins: Bool
}

struct ClimbState: Codable, Equatable, Sendable {
    var run: ClimbRun?
    var record: ClimbRecord = ClimbRecord()
    /// 승리 직후 유물 선택을 기다리는 오퍼. 비어 있으면 선택 대기 아님.
    var pendingOffer: [ClimbRelic] = []
    /// 런 종료 후 결과 패널용 요약.
    var lastSummary: ClimbSummary?

    var isChoosingRelic: Bool { !pendingOffer.isEmpty }

    static let empty = ClimbState()
}
