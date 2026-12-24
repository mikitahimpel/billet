import Foundation
import Testing

@testable import TiersInterface

private typealias Fixtures = TiersFixtures

@Suite struct TiersWireTests {
  @Test func aGameDecodesFromTheServersShape() {
    let game = Fixtures.game(
      mine: Fixtures.rankedMine, partner: "ranked", state: "open", result: Fixtures.openResult)
    #expect(game.theme.cards.count == 4)
    #expect(game.card("pizza")?.emoji == "🍕")
    #expect(game.mine?.ranking["salad"] == .d)
    #expect(game.result?.sameRow == ["pizza", "tacos"])
    #expect(game.result?.myGuesses.first?.right == true)
    #expect(game.state == .open)
  }

  @Test func aPictureOfAKindThisBuildDoesNotKnowLeavesTheWord() throws {
    let json = #"{"id":"tea","word":"Tea","picture":{"kind":"sticker","sticker":"x"}}"#
    let card = try JSONDecoder().decode(TierCard.self, from: Data(json.utf8))
    #expect(card == TierCard(id: "tea", word: "Tea"))
  }

  @Test func anImageCarriesItsSourceAndCredit() throws {
    let json = """
      {"id":"tea","word":"Tea","picture":{"kind":"image","image":"art/tea","source":"licensed",
      "attribution":"Photo by A. Person, CC BY 4.0"}}
      """
    let card = try JSONDecoder().decode(TierCard.self, from: Data(json.utf8))
    #expect(
      card.picture
        == .image(image: "art/tea", source: .licensed, attribution: "Photo by A. Person, CC BY 4.0")
    )
    #expect(card.emoji == nil)
  }

  @Test func onlyThemesThePairMayPlayCanStart() {
    #expect(Fixtures.home().canStart("dinners"))
    #expect(!Fixtures.home().canStart("gifts"))
    #expect(Fixtures.home(newGame: "plus").canStart("gifts"))
    #expect(!Fixtures.home(newGame: "locked").canStart("dinners"))
    #expect(!Fixtures.home(newGame: "plus").canStart("nope"))
  }

  @Test func aSavedListEncodesAsTheServerReadsIt() throws {
    let request = SaveTierListRequest(
      game: "game-1", ranking: ["pizza": .s], guesses: [TierGuess(card: "pizza", row: .a)])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    #expect(
      String(decoding: try encoder.encode(request), as: UTF8.self)
        == #"{"game":"game-1","guesses":[{"card":"pizza","row":"a"}],"ranking":{"pizza":"s"}}"#)
  }

  @Test func whilePlusIsClosedOnlyWhatCanStartIsShown() {
    let closed = Fixtures.home(plus: "closed", own: Fixtures.brunch)
    #expect(!closed.offersPlus)
    #expect(closed.shownThemes.map(\.slug) == ["dinners"])
    #expect(closed.shownPacks.map(\.id) == ["starter"])
    #expect(closed.shownOwnThemes.isEmpty)

    let locked = Fixtures.home(past: Fixtures.pastDinners, newGame: "locked", plus: "closed")
    #expect(locked.shownThemes.isEmpty)
    #expect(locked.shownPacks.isEmpty)

    let offered = Fixtures.home(own: Fixtures.brunch)
    #expect(offered.offersPlus)
    #expect(offered.shownThemes.map(\.slug) == ["dinners", "gifts"])
    #expect(offered.shownOwnThemes.map(\.id) == ["own-1"])
  }
}
