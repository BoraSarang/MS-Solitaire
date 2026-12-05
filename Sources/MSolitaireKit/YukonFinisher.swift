// YukonFinisher.swift — 유콘 자동 완성: 모든 카드가 앞면일 때 승리 수순을 찾는다.

import Foundation

/// 유콘 자동 완성에서 재생할 한 수.
/// `index`는 수를 두는 시점의 원본 열에서 집는 위치다.
public enum YukonFinishMove: Sendable, Hashable {
    case toFoundation(column: Int, index: Int)
    case toColumn(from: Int, index: Int, to: Int)
}

public enum YukonFinisher {
    /// 승리까지의 수순을 찾는다. 찾지 못하면 nil.
    /// 뒷면 카드가 남아 있으면 탐색하지 않는다.
    public static func finishMoves(_ game: BaseGame,
                                   nodeLimit: Int = 120_000,
                                   timeLimit: TimeInterval = 0.5) -> [YukonFinishMove]? {
        guard game.kind == .yukon, game.status == .playing else { return nil }
        var columns: [[Card]] = []
        for column in 0..<Yukon.columns {
            let cards = game.pile(PileID(.tableau, column))
            guard cards.allSatisfy(\.isFaceUp) else { return nil }
            columns.append(cards)
        }
        var foundation: [Suit: [Card]] = [:]
        for suit in Suit.allCases { foundation[suit] = [] }
        for f in 0..<4 {
            guard let top = game.topCard(PileID(.foundation, f)) else { continue }
            foundation[top.suit] = game.pile(PileID(.foundation, f))
        }
        var solver = Solver(columns: columns, foundation: foundation,
                            nodeLimit: nodeLimit, timeLimit: timeLimit)
        return solver.run()
    }

    private struct Solver {
        var columns: [[Card]]
        var foundation: [Suit: [Card]]
        let nodeLimit: Int
        let deadline: Date
        var nodes = 0
        var visited: Set<Int> = []
        var moves: [YukonFinishMove] = []
        var aborted = false

        init(columns: [[Card]], foundation: [Suit: [Card]],
             nodeLimit: Int, timeLimit: TimeInterval) {
            self.columns = columns
            self.foundation = foundation
            self.nodeLimit = nodeLimit
            self.deadline = Date().addingTimeInterval(timeLimit)
        }

        mutating func run() -> [YukonFinishMove]? {
            if isWon { return [] }
            return search() ? moves : nil
        }

        private var isWon: Bool {
            Suit.allCases.allSatisfy { foundation[$0]?.count == 13 }
        }

        private mutating func search() -> Bool {
            nodes += 1
            if nodes > nodeLimit || (nodes & 0x3FF == 0 && Date() > deadline) {
                aborted = true
                return false
            }
            if isWon { return true }
            if !visited.insert(hash()).inserted { return false }

            for move in orderedMoves() {
                guard let token = apply(move) else { continue }
                moves.append(move)
                if search() { return true }
                moves.removeLast()
                undo(token)
                if aborted { return false }
            }
            return false
        }

        private func orderedMoves() -> [YukonFinishMove] {
            var foundationMoves: [YukonFinishMove] = []
            // (이동, 길이, 시작 랭크, 빈 열 여부)
            var tableauMoves: [(YukonFinishMove, Int, Int, Bool)] = []

            for s in 0..<columns.count where !columns[s].isEmpty {
                if let top = columns[s].last,
                   top.rank.rawValue == (foundation[top.suit]?.last?.rank.rawValue ?? 0) + 1 {
                    foundationMoves.append(.toFoundation(column: s, index: columns[s].count - 1))
                }
                for i in 0..<columns[s].count {
                    let card = columns[s][i]
                    for d in 0..<columns.count where d != s {
                        if let destTop = columns[d].last {
                            guard destTop.rank.rawValue == card.rank.rawValue + 1,
                                  destTop.suit.isRed != card.suit.isRed else { continue }
                            // 열 전체를 다른 열 위로 옮기면 빈 열이 하나 늘어난다.
                            tableauMoves.append((.toColumn(from: s, index: i, to: d),
                                                 columns[s].count - i,
                                                 card.rank.rawValue, false))
                        } else if i > 0 {
                            // 빈 열로 열 전체를 옮기는 것은 자리만 바꾸는 수다.
                            tableauMoves.append((.toColumn(from: s, index: i, to: d),
                                                 columns[s].count - i,
                                                 card.rank.rawValue, true))
                        }
                    }
                }
            }

            // 짧은 수를 먼저, 낮은 카드를 먼저, 빈 열은 나중에.
            tableauMoves.sort {
                if $0.1 != $1.1 { return $0.1 < $1.1 }
                if $0.2 != $1.2 { return $0.2 < $1.2 }
                return $0.3 && !$1.3
            }
            return foundationMoves + tableauMoves.map(\.0)
        }

        private enum UndoToken {
            case foundation(card: Card, column: Int)
            case tableau(cards: [Card], from: Int, index: Int, to: Int)
        }

        private mutating func apply(_ move: YukonFinishMove) -> UndoToken? {
            switch move {
            case .toFoundation(let column, let index):
                guard index == columns[column].count - 1 else { return nil }
                let card = columns[column].removeLast()
                foundation[card.suit, default: []].append(card)
                return .foundation(card: card, column: column)
            case .toColumn(let from, let index, let to):
                guard index < columns[from].count else { return nil }
                let run = Array(columns[from][index...])
                columns[from].removeSubrange(index...)
                columns[to].append(contentsOf: run)
                return .tableau(cards: run, from: from, index: index, to: to)
            }
        }

        private mutating func undo(_ token: UndoToken) {
            switch token {
            case .foundation(let card, let column):
                foundation[card.suit]?.removeLast()
                columns[column].append(card)
            case .tableau(let cards, let from, let index, let to):
                columns[to].removeLast(cards.count)
                columns[from].insert(contentsOf: cards, at: index)
            }
        }

        private func hash() -> Int {
            var hasher = Hasher()
            for column in columns {
                for card in column {
                    hasher.combine(card.suit)
                    hasher.combine(card.rank.rawValue)
                }
                hasher.combine(255)
            }
            for suit in Suit.allCases {
                hasher.combine(foundation[suit]?.count ?? 0)
            }
            return hasher.finalize()
        }
    }
}
