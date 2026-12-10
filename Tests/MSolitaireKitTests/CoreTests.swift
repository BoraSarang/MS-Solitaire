import XCTest
@testable import MSolitaireKit

final class CoreTests: XCTestCase {

    // MARK: 도우미

    private func card(_ rank: Rank, _ suit: Suit, up: Bool = true) -> Card {
        Card(id: rank.rawValue * 4 + suit.rawValue, suit: suit, rank: rank, isFaceUp: up)
    }

    private func clear(_ game: BaseGame) {
        for i in game.piles.indices {
            game.piles[i].cards.removeAll()
        }
    }

    private func put(_ game: BaseGame, _ kind: PileKind, _ index: Int, _ cards: [Card]) {
        let id = PileID(kind, index)
        game.setCards(id, cards)
    }

    private func stack(_ ranks: [Rank], _ suit: Suit = .spades) -> [Card] {
        ranks.map { card($0, suit) }
    }

    // MARK: Klondike

    func testKlondikeDeal() {
        let game = Klondike(seed: 42, options: GameOptions(klondikeDraw: 1, spiderSuits: 1))
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 24)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 0)
        for i in 0..<7 {
            let column = game.pile(PileID(.tableau, i))
            XCTAssertEqual(column.count, i + 1)
            XCTAssertTrue(column.last!.isFaceUp)
            XCTAssertTrue(column.dropLast().allSatisfy { !$0.isFaceUp })
        }
    }

    func testKlondikeDrawOneAndThree() {
        let one = Klondike(seed: 7, options: GameOptions(klondikeDraw: 1, spiderSuits: 1))
        one.drawFromStock()
        XCTAssertEqual(one.pile(PileID(.stock, 0)).count, 23)
        XCTAssertEqual(one.pile(PileID(.waste, 0)).count, 1)

        let three = Klondike(seed: 7, options: GameOptions(klondikeDraw: 3, spiderSuits: 1))
        three.drawFromStock()
        XCTAssertEqual(three.pile(PileID(.stock, 0)).count, 21)
        XCTAssertEqual(three.pile(PileID(.waste, 0)).count, 3)
    }

    func testKlondikeRedeal() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.two, .hearts), card(.three, .clubs)])
        game.drawFromStock()
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 2)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 0)
        XCTAssertEqual(game.passes, 1)
        XCTAssertTrue(game.pile(PileID(.stock, 0)).allSatisfy { !$0.isFaceUp })
    }

    func testKlondikeTableauRules() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.eight, .spades), card(.seven, .hearts)])
        put(game, .tableau, 1, [card(.eight, .clubs)])
        XCTAssertNotNil(game.movableRun(from: PileID(.tableau, 0), at: 1))
        XCTAssertTrue(game.canDrop([card(.seven, .hearts)], from: PileID(.tableau, 0), to: PileID(.tableau, 1)))
        XCTAssertFalse(game.canDrop([card(.seven, .hearts)], from: PileID(.tableau, 0), to: PileID(.tableau, 2)))
    }

    func testKlondikeFoundationAndFlipScore() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.king, .spades, up: false), card(.ace, .spades)])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 1, to: PileID(.foundation, 0)))
        XCTAssertEqual(game.pile(PileID(.foundation, 0)).count, 1)
        XCTAssertTrue(game.pile(PileID(.tableau, 0)).last!.isFaceUp)
        XCTAssertEqual(game.score, 15) // 파운데이션 +10, 뒤집기 +5
    }

    func testKlondikeWin() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        var id = 0
        for suit in Suit.allCases {
            var cards: [Card] = []
            for rank in Rank.allCases {
                cards.append(Card(id: id, suit: suit, rank: rank))
                id += 1
            }
            put(game, .foundation, suit.rawValue, cards)
        }
        game.refreshStatus()
        XCTAssertEqual(game.status, .won)
    }

    // MARK: FreeCell

    func testFreeCellDeal() {
        let game = FreeCell(seed: 99, options: .standard)
        let counts = (0..<8).map { game.pile(PileID(.tableau, $0)).count }
        XCTAssertEqual(counts.sorted(), [6, 6, 6, 6, 7, 7, 7, 7])
        XCTAssertTrue((0..<8).allSatisfy { game.pile(PileID(.tableau, $0)).allSatisfy(\.isFaceUp) })
    }

    func testFreeCellFoundationScore() {
        let game = FreeCell(seed: 99, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.ace, .hearts)])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 0,
                                       to: PileID(.foundation, 0)))
        XCTAssertEqual(game.score, 10)
        XCTAssertTrue(game.performMove(from: PileID(.foundation, 0), at: 0,
                                       to: PileID(.tableau, 0)))
        XCTAssertEqual(game.score, 0)
    }

    func testFreeCellEmptyColumnAcceptsAnyCard() {
        let game = FreeCell(seed: 99, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.two, .hearts)])
        XCTAssertTrue(game.canDrop([card(.two, .hearts)], from: PileID(.tableau, 0),
                                    to: PileID(.tableau, 1)))
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 0,
                                       to: PileID(.tableau, 1)))
        XCTAssertEqual(game.pile(PileID(.tableau, 1)).count, 1)
    }

    func testFreeCellSupermoveCapacity() {
        let game = FreeCell(seed: 99, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.nine, .spades), card(.eight, .hearts), card(.seven, .clubs)])
        put(game, .tableau, 1, [card(.ten, .diamonds)])
        for i in 0..<4 { put(game, .freeCell, i, [card(.ace, .spades)]) }
        for i in 2..<8 { put(game, .tableau, i, [card(.ace, .spades)]) }
        let run = game.movableRun(from: PileID(.tableau, 0), at: 0)!
        XCTAssertEqual(run.count, 3)
        XCTAssertFalse(game.canDrop(run, from: PileID(.tableau, 0), to: PileID(.tableau, 1)))
        // 빈 프리셀 2칸 → 3장 이동 가능.
        put(game, .freeCell, 0, [])
        put(game, .freeCell, 1, [])
        XCTAssertTrue(game.canDrop(run, from: PileID(.tableau, 0), to: PileID(.tableau, 1)))
    }

    func testFreeCellCellMove() {
        let game = FreeCell(seed: 99, options: .standard)
        let top = game.topCard(PileID(.tableau, 0))!
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: game.pile(PileID(.tableau, 0)).count - 1,
                                       to: PileID(.freeCell, 0)))
        XCTAssertEqual(game.topCard(PileID(.freeCell, 0)), top)
    }

    // MARK: Spider

    func testSpiderDeal() {
        let game = Spider(seed: 123, options: GameOptions(klondikeDraw: 1, spiderSuits: 2))
        let total = (0..<10).reduce(0) { $0 + game.pile(PileID(.tableau, $1)).count }
        XCTAssertEqual(total, 54)
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 50)
        XCTAssertTrue((0..<10).allSatisfy { i in
            let column = game.pile(PileID(.tableau, i))
            return column.last!.isFaceUp && column.dropLast().allSatisfy { !$0.isFaceUp }
        })
    }

    func testSpiderRunMustMatchSuit() {
        let game = Spider(seed: 123, options: .standard)
        clear(game)
        put(game, .tableau, 0, stack([.nine, .eight, .seven], .spades))
        XCTAssertEqual(game.movableRun(from: PileID(.tableau, 0), at: 0)?.count, 3)
        put(game, .tableau, 1, [card(.nine, .spades), card(.eight, .hearts)])
        XCTAssertNil(game.movableRun(from: PileID(.tableau, 1), at: 0))
    }

    func testSpiderStockBlockedByEmptyColumn() {
        let game = Spider(seed: 123, options: .standard)
        XCTAssertTrue(game.canDealStock)
        clear(game)
        put(game, .stock, 0, (0..<10).map { _ in card(.ace, .spades, up: false) })
        XCTAssertFalse(game.canDealStock)
    }

    func testSpiderStockLockedForeverButPlayableContinues() {
        let game = Spider(seed: 123, options: .standard)
        clear(game)
        put(game, .stock, 0, (0..<10).map { _ in card(.ace, .spades, up: false) })
        put(game, .tableau, 0, [card(.nine, .spades)])
        put(game, .tableau, 1, [card(.eight, .spades)])
        // 탁자 2장으로는 10열을 모두 채울 수 없으므로 스톡 10장은 영구히 잠긴다.
        XCTAssertTrue(game.isStockLockedForever)
        // 그래도 8을 9 위로 옮길 수 있으므로 패배가 아니다(MS Solitaire Collection 동작).
        XCTAssertEqual(game.hint()?.action.rawValue, "move")
        game.refreshStatus()
        XCTAssertEqual(game.status, .playing)
    }

    func testSpiderNoMovesEndsGame() {
        let game = Spider(seed: 123, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.nine, .spades)])
        put(game, .tableau, 1, [card(.nine, .hearts)])
        put(game, .tableau, 2, [card(.nine, .diamonds)])
        // 스톡이 비었고 9끼리는 내려놓을 수 없다. 빈 열로 통째로 옮기는 것도 무진전 수.
        XCTAssertEqual(game.hint()?.action.rawValue, "none")
        game.refreshStatus()
        XCTAssertEqual(game.status, .lost)
    }

    func testSpiderStockReachableWithTenTableauCards() {
        let game = Spider(seed: 123, options: .standard)
        clear(game)
        put(game, .stock, 0, (0..<10).map { _ in card(.ace, .spades, up: false) })
        for i in 0..<10 {
            put(game, .tableau, i, [card(.nine, .spades)])
        }
        XCTAssertFalse(game.isStockLockedForever)
    }

    func testSpiderCompletedSet() {
        let game = Spider(seed: 123, options: .standard)
        clear(game)
        var cards: [Card] = []
        var id = 900
        for rank in Rank.allCases.reversed() {
            cards.append(Card(id: id, suit: .spades, rank: rank))
            id += 1
        }
        put(game, .tableau, 0, [card(.two, .hearts, up: false)] + cards)
        game.checkSets()
        XCTAssertEqual(game.pile(PileID(.foundation, 0)).count, 13)
        XCTAssertEqual(game.score, 600)
        XCTAssertEqual(game.pile(PileID(.tableau, 0)).count, 1)
        XCTAssertTrue(game.pile(PileID(.tableau, 0)).last!.isFaceUp)
    }

    // MARK: Pyramid

    func testPyramidDealAndAvailability() {
        let game = Pyramid(seed: 5, options: .standard)
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 24)
        XCTAssertTrue(game.pile(PileID(.stock, 0)).allSatisfy(\.isFaceUp),
                      "MS와 같이 스톡은 앞면")
        XCTAssertTrue(game.isAvailable(PileID(.stock, 0)), "스톡 맨 위 사용 가능")
        let slots = game.slotIDs.filter { !game.pile($0).isEmpty }
        XCTAssertEqual(slots.count, 28)
        XCTAssertTrue(game.isAvailable(PileID(.pyramid, 21)))
        XCTAssertFalse(game.isAvailable(PileID(.pyramid, 0)))
    }

    func testPyramidStockPairs() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .stock, 0, [card(.five, .hearts), card(.six, .clubs)])
        put(game, .waste, 0, [card(.seven, .spades)])
        XCTAssertTrue(game.canPair(PileID(.stock, 0), PileID(.waste, 0)))
        XCTAssertTrue(game.removePair(PileID(.stock, 0), PileID(.waste, 0)))
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 1)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 0)
        XCTAssertEqual(game.score, 5)

        let second = Pyramid(seed: 5, options: .standard)
        clear(second)
        put(second, .stock, 0, [card(.seven, .spades)])
        put(second, .pyramid, 21, [card(.six, .hearts)])
        XCTAssertTrue(second.removePair(PileID(.stock, 0), PileID(.pyramid, 21)))
        XCTAssertEqual(second.score, 30) // +5 제거, +25 마지막 줄
    }

    func testPyramidStockKingAndFaceUpRecycle() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .stock, 0, [card(.king, .spades)])
        XCTAssertTrue(game.removePair(PileID(.stock, 0), nil))
        XCTAssertEqual(game.score, 5)

        let recycled = Pyramid(seed: 5, options: .standard)
        clear(recycled)
        put(recycled, .waste, 0, [card(.five, .hearts)])
        recycled.drawFromStock()
        XCTAssertEqual(recycled.passes, 1)
        XCTAssertTrue(recycled.pile(PileID(.stock, 0)).allSatisfy(\.isFaceUp),
                      "재순환한 스톡도 앞면")
    }

    func testPyramidPairAndKing() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .pyramid, 0, [card(.ace, .diamonds)])
        put(game, .pyramid, 21, [card(.six, .hearts)])
        put(game, .pyramid, 22, [card(.seven, .spades)])
        XCTAssertTrue(game.removePair(PileID(.pyramid, 21), PileID(.pyramid, 22)))
        XCTAssertEqual(game.score, 30) // +5 제거, +25 마지막 줄

        // 위 판은 더 둘 수 없어 종료되므로, King 단독 제거는 새 판에서 확인한다.
        let king = Pyramid(seed: 5, options: .standard)
        clear(king)
        put(king, .pyramid, 23, [card(.king, .clubs)])
        XCTAssertTrue(king.removePair(PileID(.pyramid, 23), nil))
        XCTAssertEqual(king.score, 30) // +5 제거, +25 마지막 줄
    }

    func testPyramidRowBonus() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .pyramid, 21, [card(.six, .hearts)])
        put(game, .waste, 0, [card(.seven, .spades)])
        XCTAssertTrue(game.removePair(PileID(.pyramid, 21), PileID(.waste, 0)))
        XCTAssertEqual(game.score, 30) // +5 제거, +25 마지막 줄
    }

    func testPyramidThreePasses() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        // 피라미드가 비면 즉시 승리하므로, 짝이 되지 않는 카드를 남겨 둔다.
        put(game, .pyramid, 21, [card(.two, .clubs)])
        put(game, .waste, 0, [card(.five, .hearts)])
        game.drawFromStock()
        XCTAssertEqual(game.passes, 1)
        clear(game)
        put(game, .pyramid, 21, [card(.two, .clubs)])
        put(game, .waste, 0, [card(.five, .hearts)])
        game.drawFromStock()
        XCTAssertEqual(game.passes, 2)
        clear(game)
        put(game, .pyramid, 21, [card(.two, .clubs)])
        put(game, .waste, 0, [card(.five, .hearts)])
        game.drawFromStock()
        XCTAssertEqual(game.passes, 2)
    }

    func testPyramidWinAndLoss() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .pyramid, 0, [card(.king, .hearts)])
        XCTAssertTrue(game.removePair(PileID(.pyramid, 0), nil))
        XCTAssertEqual(game.status, .won)

        let lost = Pyramid(seed: 5, options: .standard)
        clear(lost)
        put(lost, .pyramid, 21, [card(.six, .hearts)])
        put(lost, .waste, 0, [card(.five, .spades)])
        lost.passes = 2
        lost.drawFromStock()
        XCTAssertEqual(lost.status, .lost)

        // 스톡·웨이스트가 모두 비었고 짝이 없으면 패스가 남아도 패배.
        let stuck = Pyramid(seed: 5, options: .standard)
        clear(stuck)
        put(stuck, .pyramid, 21, [card(.six, .hearts)])
        stuck.updateStatus()
        XCTAssertEqual(stuck.status, .lost)
    }

    // MARK: TriPeaks

    func testTriPeaksDeal() {
        let game = TriPeaks(seed: 11, options: .standard)
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 23)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 1)
        XCTAssertEqual(game.availableSlots().count, 10)
        XCTAssertTrue(game.availableSlots().allSatisfy { $0 >= 18 })
    }

    func testTriPeaksAdjacencyWrap() {
        XCTAssertTrue(TriPeaks.adjacent(.king, .ace))
        XCTAssertTrue(TriPeaks.adjacent(.ace, .two))
        XCTAssertFalse(TriPeaks.adjacent(.ace, .three))
        XCTAssertFalse(TriPeaks.adjacent(.two, .four))
    }

    func testTriPeaksChainAndFlip() {
        let game = TriPeaks(seed: 11, options: .standard)
        clear(game)
        put(game, .peak, 18, [card(.six, .spades)])
        put(game, .peak, 19, [card(.seven, .hearts)])
        put(game, .peak, 9, [card(.eight, .clubs, up: false)])
        put(game, .waste, 0, [card(.five, .diamonds)])
        XCTAssertTrue(game.play(slot: 18))
        XCTAssertEqual(game.streak, 1)
        XCTAssertTrue(game.play(slot: 19))
        XCTAssertEqual(game.streak, 2)
        XCTAssertEqual(game.score, 3)
        XCTAssertTrue(game.topCard(PileID(.peak, 9))!.isFaceUp)
    }

    func testTriPeaksStockResetsStreak() {
        let game = TriPeaks(seed: 11, options: .standard)
        clear(game)
        put(game, .peak, 18, [card(.six, .spades)])
        put(game, .peak, 20, [card(.two, .hearts)])
        put(game, .waste, 0, [card(.five, .diamonds)])
        put(game, .stock, 0, [card(.ace, .clubs, up: false)])
        XCTAssertTrue(game.play(slot: 18))
        XCTAssertEqual(game.streak, 1)
        game.drawFromStock()
        XCTAssertEqual(game.streak, 0)
        XCTAssertEqual(game.score, 1)
    }

    func testTriPeaksWinAndLoss() {
        let game = TriPeaks(seed: 11, options: .standard)
        clear(game)
        put(game, .peak, 18, [card(.six, .spades)])
        put(game, .waste, 0, [card(.five, .diamonds)])
        XCTAssertTrue(game.play(slot: 18))
        XCTAssertEqual(game.status, .won)
        XCTAssertEqual(game.score, 51) // 연속 1 + 클리어 50

        let lost = TriPeaks(seed: 11, options: .standard)
        clear(lost)
        put(lost, .peak, 18, [card(.seven, .spades)])
        put(lost, .waste, 0, [card(.five, .diamonds)])
        lost.updateStatus()
        XCTAssertEqual(lost.status, .lost)
    }

    // MARK: Golf

    func testGolfDeal() {
        let game = Golf(seed: 42, options: .standard)
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 16)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 1)
        for i in 0..<Golf.columns {
            let column = game.pile(PileID(.tableau, i))
            XCTAssertEqual(column.count, Golf.columnHeight)
            XCTAssertTrue(column.allSatisfy(\.isFaceUp))
        }
        XCTAssertEqual(game.piles.reduce(0) { $0 + $1.cards.count }, 52)
    }

    func testGolfRankAdjacencyAndAceKing() {
        let game = Golf(seed: 1, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.seven, .hearts)])
        put(game, .tableau, 0, [card(.eight, .spades)])
        put(game, .tableau, 1, [card(.six, .clubs)])
        put(game, .tableau, 2, [card(.nine, .diamonds)])
        put(game, .tableau, 3, [card(.king, .spades)])
        XCTAssertTrue(game.canDrop([card(.eight, .spades)],
                                   from: PileID(.tableau, 0), to: PileID(.waste, 0)))
        XCTAssertTrue(game.canDrop([card(.six, .clubs)],
                                   from: PileID(.tableau, 1), to: PileID(.waste, 0)))
        XCTAssertFalse(game.canDrop([card(.nine, .diamonds)],
                                    from: PileID(.tableau, 2), to: PileID(.waste, 0)))
        // A와 K는 이어지지 않는다(클래식 골프).
        put(game, .waste, 0, [card(.ace, .hearts)])
        XCTAssertFalse(game.canDrop([card(.king, .spades)],
                                    from: PileID(.tableau, 3), to: PileID(.waste, 0)))
    }

    func testGolfMoveScoresAndWin() {
        let game = Golf(seed: 1, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.five, .hearts)])
        put(game, .tableau, 0, [card(.six, .spades)])
        put(game, .tableau, 1, [card(.seven, .clubs)])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 0, to: PileID(.waste, 0)))
        XCTAssertEqual(game.score, 5)
        XCTAssertEqual(game.moves, 1)
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 1), at: 0, to: PileID(.waste, 0)))
        XCTAssertEqual(game.status, .won)
        XCTAssertEqual(game.score, 110) // 회수 2장 + 클리어 100
    }

    func testGolfStockAndLoss() {
        let game = Golf(seed: 3, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.five, .hearts)])
        put(game, .stock, 0, [card(.two, .clubs, up: false)])
        put(game, .tableau, 0, [card(.nine, .spades)])
        game.drawFromStock()
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 0)
        XCTAssertEqual(game.pile(PileID(.waste, 0)).count, 2)
        XCTAssertEqual(game.status, .lost)
    }

    // MARK: Yukon

    func testYukonDeal() {
        let game = Yukon(seed: 42, options: .standard)
        for i in 0..<Yukon.columns {
            let column = game.pile(PileID(.tableau, i))
            if i == 0 {
                XCTAssertEqual(column.count, 1)
                XCTAssertTrue(column[0].isFaceUp)
            } else {
                XCTAssertEqual(column.count, i + 5)
                XCTAssertTrue(column.prefix(i).allSatisfy { !$0.isFaceUp })
                XCTAssertTrue(column.suffix(5).allSatisfy(\.isFaceUp))
            }
        }
        XCTAssertEqual(game.piles.reduce(0) { $0 + $1.cards.count }, 52)
        XCTAssertTrue((0..<4).allSatisfy { game.pile(PileID(.foundation, $0)).isEmpty })
    }

    func testYukonRunAndEmptyColumn() {
        let game = Yukon(seed: 1, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.eight, .spades), card(.seven, .hearts), card(.six, .clubs)])
        put(game, .tableau, 1, [card(.eight, .clubs)])
        put(game, .tableau, 2, [card(.nine, .spades)])
        // 앞면 카드와 그 위 카드를 한 묶음으로 집는다.
        XCTAssertEqual(game.movableRun(from: PileID(.tableau, 0), at: 1)?.count, 2)
        XCTAssertTrue(game.canDrop([card(.seven, .hearts)],
                                   from: PileID(.tableau, 0), to: PileID(.tableau, 1)))
        // 같은 색 9♠ 위에는 못 놓는다.
        XCTAssertFalse(game.canDrop([card(.seven, .hearts)],
                                    from: PileID(.tableau, 0), to: PileID(.tableau, 2)))
        // 빈 열에는 아무 카드나 놓는다.
        XCTAssertTrue(game.canDrop([card(.seven, .hearts)],
                                   from: PileID(.tableau, 0), to: PileID(.tableau, 3)))
    }

    func testYukonFlipAndFoundationScore() {
        let game = Yukon(seed: 1, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.eight, .spades, up: false), card(.seven, .hearts)])
        put(game, .tableau, 1, [card(.eight, .clubs)])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 1, to: PileID(.tableau, 1)))
        XCTAssertEqual(game.score, 5) // 소스 뒷면 뒤집기
        XCTAssertTrue(game.pile(PileID(.tableau, 0)).last?.isFaceUp == true)

        put(game, .foundation, 0, [card(.ace, .hearts)])
        put(game, .tableau, 2, [card(.two, .hearts)])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 2), at: 0, to: PileID(.foundation, 0)))
        XCTAssertEqual(game.score, 15) // 기초 +10
        XCTAssertEqual(game.moves, 2)
    }

    func testYukonWin() {
        let game = Yukon(seed: 1, options: .standard)
        clear(game)
        let deck = Deck.make()
        for suit in Suit.allCases {
            let cards = deck.filter { $0.suit == suit }
                .sorted { $0.rank.rawValue < $1.rank.rawValue }
            put(game, .foundation, suit.rawValue, cards)
        }
        game.refreshStatus()
        XCTAssertEqual(game.status, .won)
    }

    // MARK: 자동 완성

    func testYukonFinisherFindsTableauRearrangement() {
        let game = Yukon(seed: 1, options: .standard)
        clear(game)
        let deck = Deck.make()
        for suit in Suit.allCases {
            let nine = deck.filter { $0.suit == suit && $0.rank.rawValue <= 9 }
                .sorted { $0.rank.rawValue < $1.rank.rawValue }
            put(game, .foundation, suit.rawValue, nine)
        }
        // 각 열의 10·J·Q를 K가 가린다. K를 빈 열로 옮겨야 기초로 올릴 수 있다.
        put(game, .tableau, 0, [card(.queen, .spades), card(.jack, .spades),
                                card(.ten, .spades), card(.king, .hearts)])
        put(game, .tableau, 1, [card(.queen, .hearts), card(.jack, .hearts),
                                card(.ten, .hearts), card(.king, .clubs)])
        put(game, .tableau, 2, [card(.queen, .diamonds), card(.jack, .diamonds),
                                card(.ten, .diamonds), card(.king, .diamonds)])
        put(game, .tableau, 3, [card(.queen, .clubs), card(.jack, .clubs),
                                card(.ten, .clubs), card(.king, .spades)])
        XCTAssertEqual(game.piles.reduce(0) { $0 + $1.cards.count }, 52)

        guard let moves = YukonFinisher.finishMoves(game) else {
            return XCTFail("유콘 종반 수순을 찾지 못함")
        }
        XCTAssertFalse(moves.isEmpty)
        for move in moves {
            switch move {
            case .toFoundation(let column, let index):
                var moved = false
                for f in 0..<4 where game.canDrop([game.pile(PileID(.tableau, column))[index]],
                                                  from: PileID(.tableau, column),
                                                  to: PileID(.foundation, f)) {
                    if game.performMove(from: PileID(.tableau, column), at: index,
                                        to: PileID(.foundation, f)) {
                        moved = true
                        break
                    }
                }
                XCTAssertTrue(moved, "유콘 완성 수순 적용")
            case .toColumn(let from, let index, let to):
                XCTAssertTrue(game.performMove(from: PileID(.tableau, from), at: index,
                                               to: PileID(.tableau, to)),
                              "유콘 완성 수순 적용")
            }
            if game.status == .won { break }
        }
        XCTAssertEqual(game.status, .won)
    }

    func testYukonFinisherNeedsAllFaceUp() {
        let game = Yukon(seed: 1, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.king, .spades, up: false)])
        XCTAssertNil(YukonFinisher.finishMoves(game))
    }

    func testGolfFinisherClearsChain() {
        let game = Golf(seed: 1, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.five, .hearts)])
        put(game, .tableau, 0, [card(.seven, .spades), card(.six, .spades)])
        put(game, .tableau, 1, [card(.eight, .clubs)])
        guard let order = GolfFinisher.clearOrder(game) else {
            return XCTFail("골프 종반 수순을 찾지 못함")
        }
        XCTAssertEqual(order, [0, 0, 1])
        for column in order {
            let id = PileID(.tableau, column)
            XCTAssertTrue(game.performMove(from: id, at: game.count(id) - 1,
                                           to: PileID(.waste, 0)))
        }
        XCTAssertEqual(game.status, .won)
    }

    func testGolfFinisherRejectsDeadEnd() {
        let game = Golf(seed: 1, options: .standard)
        clear(game)
        put(game, .waste, 0, [card(.five, .hearts)])
        put(game, .tableau, 0, [card(.nine, .spades)])
        put(game, .tableau, 1, [card(.king, .clubs)])
        XCTAssertNil(GolfFinisher.clearOrder(game))
    }

    // MARK: 힌트

    func testKlondikeHintSkipsImmediateReverse() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        let from = PileID(.tableau, 0)
        let to = PileID(.tableau, 1)
        put(game, .tableau, 0, [card(.eight, .spades), card(.seven, .hearts)])
        put(game, .tableau, 1, [card(.eight, .clubs)])

        XCTAssertEqual(game.hint(), Hint(action: .move, from: from, to: to, cardIndex: 1))
        XCTAssertTrue(game.performMove(from: from, at: 1, to: to))
        // 되돌리는 수밖에 없으면 힌트를 주지 않는다.
        XCTAssertEqual(game.hint(), Hint(action: .none))
    }

    func testKlondikeHintSkipsFutileColumnMove() {
        let game = Klondike(seed: 7, options: .standard)
        clear(game)
        put(game, .tableau, 0, [card(.seven, .hearts)])

        // 열 전체를 빈 열로 옮기는 것은 자리만 바꾸는 무진전 수다.
        XCTAssertEqual(game.hint(), Hint(action: .none))
    }

    func testPyramidHintSkipsLosingPair() {
        let game = Pyramid(seed: 5, options: .standard)
        clear(game)
        put(game, .pyramid, 21, [card(.six, .hearts)])
        put(game, .pyramid, 22, [card(.seven, .spades)])
        put(game, .pyramid, 23, [card(.two, .clubs)])

        // 6+7을 지우면 2만 남아 확정 패배다. 스톡도 없으니 조언할 수가 없다.
        XCTAssertEqual(game.hint(), Hint(action: .none))
    }

    func testTriPeaksHintSkipsLosingPlay() {
        let game = TriPeaks(seed: 11, options: .standard)
        clear(game)
        put(game, .peak, 18, [card(.six, .spades)])
        put(game, .peak, 19, [card(.nine, .hearts)])
        put(game, .waste, 0, [card(.five, .diamonds)])

        // 6을 걷으면 9만 남아 확정 패배다. 스톡도 없으니 조언할 수가 없다.
        XCTAssertEqual(game.hint(), Hint(action: .none))
    }

    // MARK: 스냅숏·공장

    func testSnapshotRestore() {
        let game = Klondike(seed: 21, options: .standard)
        let before = game.snapshot()
        game.drawFromStock()
        XCTAssertNotEqual(game.pile(PileID(.stock, 0)).count, before.piles.first { $0.id == PileID(.stock, 0) }!.cards.count)
        game.restore(before)
        XCTAssertEqual(game.pile(PileID(.stock, 0)).count, 24)
        XCTAssertEqual(game.moves, 0)
    }

    func testPyramidSolverReadsRealRanks() {
        // 감사 솔버는 cardCode(0...51)를 cardRank로 읽는다. 예전에는 슬롯에
        // rank.rawValue(1...13)를 넣어 모든 카드가 한 칸씩 밀렸고, 풀 수 없는 판을
        // 60노드 만에 "풀림"으로 잘못 판정했다. 아래 시드는 그때 주간 0단계로 나갔던 판이다.
        let stuck = Solvability.solve(kind: .pyramid, seed: 1_733_466_192_384_284_346,
                                      nodeLimit: 500_000)
        XCTAssertFalse(stuck.solved, "랭크가 밀리면 이 판이 풀린 것으로 나온다")
        let replacement = Solvability.solve(kind: .pyramid, seed: 1_733_466_192_384_284_347,
                                            nodeLimit: 5_000)
        XCTAssertTrue(replacement.solved, "교체 시드는 실제 규칙으로 풀린다")
    }

    func testKlondikeSolverPathReplaysOnEngine() {
        // 퍼즐 감사가 쓰는 경로를 실제 엔진에 재생해 승리·이동 수가 맞는지 본다.
        // game.klondike#1 시드(3장 드로우)이며 감사와 같은 감점 100을 쓴다.
        let seed: UInt64 = 6_535_465_206_573_993_315
        let options = GameOptions(klondikeDraw: 3)
        let report = Solvability.solveWithSteps(kind: .klondike, seed: seed,
                                                options: options,
                                                nodeLimit: 20_000,
                                                depthPenalty: 100)
        XCTAssertTrue(report.solved)
        XCTAssertFalse(report.steps.isEmpty)

        let game = GameFactory.make(kind: .klondike, seed: seed, options: options)
        let stock = PileID(.stock, 0)
        let waste = PileID(.waste, 0)
        var failure: String?
        for (index, step) in report.steps.enumerated() {
            let ok: Bool
            switch step.kind {
            case .draw:
                ok = !game.pile(stock).isEmpty
                if ok { game.drawFromStock() }
            case .recycle:
                ok = game.pile(stock).isEmpty && !game.pile(waste).isEmpty
                if ok { game.drawFromStock() }
            case .wasteToFoundation(let foundation):
                ok = !game.pile(waste).isEmpty
                    && game.performMove(from: waste, at: game.pile(waste).count - 1,
                                        to: PileID(.foundation, foundation))
            case .wasteToColumn(let column):
                ok = !game.pile(waste).isEmpty
                    && game.performMove(from: waste, at: game.pile(waste).count - 1,
                                        to: PileID(.tableau, column))
            case .columnToFoundation(let column, let foundation):
                let pile = game.pile(PileID(.tableau, column))
                ok = !pile.isEmpty
                    && game.performMove(from: PileID(.tableau, column),
                                        at: pile.count - 1,
                                        to: PileID(.foundation, foundation))
            case .columnToColumn(let from, let count, let to):
                let size = game.pile(PileID(.tableau, from)).count
                ok = size >= count
                    && game.performMove(from: PileID(.tableau, from),
                                        at: size - count,
                                        to: PileID(.tableau, to))
            case .cellToFoundation(let cell, let foundation):
                let pile = game.pile(PileID(.freeCell, cell))
                ok = !pile.isEmpty
                    && game.performMove(from: PileID(.freeCell, cell),
                                        at: pile.count - 1,
                                        to: PileID(.foundation, foundation))
            case .cellToColumn(let cell, let column):
                let pile = game.pile(PileID(.freeCell, cell))
                ok = !pile.isEmpty
                    && game.performMove(from: PileID(.freeCell, cell),
                                        at: pile.count - 1,
                                        to: PileID(.tableau, column))
            case .columnToCell(let column, let cell):
                let pile = game.pile(PileID(.tableau, column))
                ok = !pile.isEmpty
                    && game.performMove(from: PileID(.tableau, column),
                                        at: pile.count - 1,
                                        to: PileID(.freeCell, cell))
            case .pyramidRemove, .peakToWaste, .stockDeal:
                // 클론다이크 경로에는 나오지 않는다.
                ok = false
            }
            if !ok {
                failure = "step \(index + 1)/\(report.steps.count) \(step)"
                break
            }
        }
        XCTAssertNil(failure)
        XCTAssertEqual(game.status, .won)
        XCTAssertEqual(game.moves, report.steps.count)
    }

    func testFactoryMakesEveryGame() {
        for kind in GameKind.allCases {
            let game = GameFactory.make(kind: kind, seed: 2026)
            XCTAssertEqual(game.kind, kind)
            let total = game.piles.reduce(0) { $0 + $1.cards.count }
            XCTAssertGreaterThanOrEqual(total, 52, "\(kind) 카드 수")
        }
    }
}
