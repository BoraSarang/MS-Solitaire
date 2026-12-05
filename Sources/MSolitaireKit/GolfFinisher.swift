// GolfFinisher.swift — 골프 자동 완성: 남은 열 카드를 모두 걷어낼 순서를 찾는다.

import Foundation

public enum GolfFinisher {
    /// 모든 열을 웨이스트로 걷어낼 수 있는 열 선택 순서를 찾는다. 없으면 nil.
    public static func clearOrder(_ game: BaseGame,
                                  nodeLimit: Int = 200_000,
                                  timeLimit: TimeInterval = 0.4) -> [Int]? {
        guard game.kind == .golf, game.status == .playing else { return nil }
        guard let wasteTop = game.topCard(PileID(.waste, 0)) else { return nil }
        var columns: [[Card]] = []
        for column in 0..<Golf.columns {
            let cards = game.pile(PileID(.tableau, column))
            guard cards.allSatisfy(\.isFaceUp) else { return nil }
            columns.append(cards)
        }
        guard columns.contains(where: { !$0.isEmpty }) else { return nil }
        var solver = Solver(columns: columns, wasteRank: wasteTop.rank.rawValue,
                            nodeLimit: nodeLimit, timeLimit: timeLimit)
        return solver.run()
    }

    private struct Solver {
        var columns: [[Card]]
        var wasteRank: Int
        let nodeLimit: Int
        let deadline: Date
        var nodes = 0
        var visited: Set<Int> = []
        var order: [Int] = []

        init(columns: [[Card]], wasteRank: Int,
             nodeLimit: Int, timeLimit: TimeInterval) {
            self.columns = columns
            self.wasteRank = wasteRank
            self.nodeLimit = nodeLimit
            self.deadline = Date().addingTimeInterval(timeLimit)
        }

        mutating func run() -> [Int]? {
            if columns.allSatisfy(\.isEmpty) { return [] }
            return search() ? order : nil
        }

        private mutating func search() -> Bool {
            nodes += 1
            if nodes > nodeLimit || (nodes & 0x3FF == 0 && Date() > deadline) {
                return false
            }
            if columns.allSatisfy(\.isEmpty) { return true }
            if !visited.insert(hash()).inserted { return false }

            for column in 0..<columns.count {
                guard let top = columns[column].last,
                      abs(top.rank.rawValue - wasteRank) == 1 else { continue }
                let previous = wasteRank
                columns[column].removeLast()
                wasteRank = top.rank.rawValue
                order.append(column)
                if search() { return true }
                order.removeLast()
                wasteRank = previous
                columns[column].append(top)
            }
            return false
        }

        private func hash() -> Int {
            var hasher = Hasher()
            hasher.combine(wasteRank)
            for column in columns { hasher.combine(column.count) }
            return hasher.finalize()
        }
    }
}
