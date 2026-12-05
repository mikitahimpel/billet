import Foundation
import Testing

@testable import TiersInterface

@Suite struct TiersBoardTests {
  private let cards = TiersFixtures.cards.map { TierCard(id: $0, word: $0.capitalized) }

  @Test func aDropPlacesACardAndAnotherDropMovesIt() {
    var board = TierBoard(cards: cards)
    board.place("pizza", in: .s)
    board.place("pizza", in: .c)
    #expect(board.row(of: "pizza") == .c)
    #expect(board.cards(in: .s).isEmpty)
    #expect(board.placedCount == 1)
    board.place("pizza", in: nil)
    #expect(board.unplaced.map(\.id) == TiersFixtures.cards)
  }

  @Test func aDropAtAPlaceGoesBeforeTheCardThereAndPastTheEndGoesLast() {
    var board = TierBoard(cards: cards)
    board.place("pizza", in: .s)
    board.place("ramen", in: .s)
    board.place("tacos", in: .s, at: 0)
    #expect(board.cards(in: .s).map(\.id) == ["tacos", "pizza", "ramen"])
    board.place("pizza", in: .s, at: 99)
    #expect(board.cards(in: .s).map(\.id) == ["tacos", "ramen", "pizza"])
    board.place("pizza", in: .s, at: 1)
    #expect(board.cards(in: .s).map(\.id) == ["tacos", "pizza", "ramen"])
  }

  @Test func aCardBackInTheTrayTakesItsPlaceInTheTheme() {
    var board = TierBoard(cards: cards)
    board.place(cards[0].id, in: .a, at: 0)
    board.place(cards[0].id, in: nil)
    #expect(board.unplaced.map(\.id) == TiersFixtures.cards)
  }

  @Test func aTapPicksACardAndATapOnARowPlacesIt() {
    var board = TierBoard(cards: cards)
    board.tapRow(.a)
    #expect(board.placedCount == 0)
    board.pick("ramen")
    #expect(board.picked == "ramen")
    board.tapRow(.a)
    #expect(board.row(of: "ramen") == .a)
    #expect(board.picked == nil)
  }

  @Test func aSecondTapOnThePickedCardPutsItDown() {
    var board = TierBoard(cards: cards)
    board.pick("ramen")
    board.pick("ramen")
    #expect(board.picked == nil)
    board.pick("ramen")
    board.tapUnplaced()
    #expect(board.row(of: "ramen") == nil)
  }

  @Test func itIsCompleteOnceEveryCardHasARow() {
    var board = TierBoard(cards: cards)
    for id in TiersFixtures.cards.dropLast() { board.place(id, in: .b) }
    #expect(!board.isComplete)
    board.place("salad", in: .d)
    #expect(board.isComplete)
    #expect(board.rows.count == 4)
  }

  @Test func aCardThatIsNotInTheGameIsIgnored() {
    var board = TierBoard(cards: cards, rows: ["sushi": .s, "pizza": .a])
    board.place("sushi", in: .b)
    board.pick("sushi")
    #expect(board.rows == ["pizza": .a])
    #expect(board.picked == nil)
  }

  @Test func rowsAreLettersInOrder() {
    #expect(TierRow.allCases.map(\.letter) == ["S", "A", "B", "C", "D"])
    #expect(TierRow.s < TierRow.d)
  }
}
