// MakeGame.swift — 게임 종류별 생성기.

import Foundation

public enum GameFactory {
    public static func make(kind: GameKind, seed: UInt64, options: GameOptions = .standard) -> BaseGame {
        switch kind {
        case .klondike: return Klondike(seed: seed, options: options)
        case .freeCell: return FreeCell(seed: seed, options: options)
        case .spider: return Spider(seed: seed, options: options)
        case .pyramid: return Pyramid(seed: seed, options: options)
        case .triPeaks: return TriPeaks(seed: seed, options: options)
        }
    }

    public static func randomSeed() -> UInt64 {
        UInt64.random(in: 1...UInt64.max)
    }
}

public extension GameKind {
    /// 게임별 기본 옵션(설정에서 바꾸지 않았을 때).
    var defaultOptions: GameOptions {
        switch self {
        case .klondike: return GameOptions(klondikeDraw: 1, spiderSuits: 1)
        case .spider: return GameOptions(klondikeDraw: 1, spiderSuits: 1)
        default: return .standard
        }
    }
}
