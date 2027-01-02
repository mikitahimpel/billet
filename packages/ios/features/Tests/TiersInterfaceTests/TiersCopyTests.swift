import Foundation
import Testing

@testable import TiersInterface

private typealias Fixtures = TiersFixtures

@Suite struct TiersCopyTests {
  @Test func theCardSaysWhereThePairStands() {
    let cases: [(TiersHome, String, String)] = [
      (
        Fixtures.home(), "Rank twelve things on your own, then see both lists side by side.",
        "Start"
      ),
      (Fixtures.home(newGame: "plus"), "Pick a theme and rank it, each on your own.", "New game"),
      (
        Fixtures.home(past: Fixtures.pastDinners, newGame: "locked"),
        "Your free game is kept here. New games come with Ourio Plus.", "Open"
      ),
      (
        Fixtures.home(past: Fixtures.pastDinners, newGame: "plus"),
        "Dinners: same row for 5 of 12.", "Open"
      ),
      (
        Fixtures.home(current: Fixtures.gameJSON(startedBy: "partner"), newGame: "busy"),
        "Mia started Dinners. Your turn.", "Rank"
      ),
      (
        Fixtures.home(current: Fixtures.gameJSON(mine: Fixtures.rankedMine), newGame: "busy"),
        "Waiting for Mia's list.", "See my list"
      ),
    ]
    for (home, line, button) in cases {
      let text = TiersCopy.card(home, partner: "Mia")
      #expect(text.line == line)
      #expect(text.button == button)
      #expect(text.action == .open)
    }
    let unpaired = TiersCopy.card(Fixtures.home(newGame: "unpaired", paired: false), partner: "Mia")
    #expect(unpaired.action == .invite)
    #expect(unpaired.button == "Invite")
  }

  @Test func whilePlusIsClosedNothingSpeaksOfIt() {
    let words = ["Plus", "free"]
    let homes = [
      Fixtures.home(plus: "closed"),
      Fixtures.home(past: Fixtures.pastDinners, plus: "closed"),
      Fixtures.home(past: Fixtures.pastDinners, newGame: "locked", plus: "closed"),
    ]
    for home in homes {
      let card = TiersCopy.card(home, partner: "Mia")
      let shown =
        [card.line, card.button, TiersCopy.plan(home), TiersCopy.pickLine(home)]
        + home.shownPacks.map { TiersCopy.packHeader($0, home: home) }
      for text in shown.compactMap(\.self) {
        #expect(!words.contains { text.contains($0) }, "\(text)")
      }
    }
    let locked = Fixtures.home(past: Fixtures.pastDinners, newGame: "locked", plus: "closed")
    #expect(TiersCopy.card(locked, partner: "Mia").line == "Dinners: same row for 5 of 12.")
    #expect(!TiersCopy.failure(.needsPlus, offersPlus: false).contains("Plus"))
    #expect(TiersCopy.failure(.needsPlus, offersPlus: true) == "This comes with Ourio Plus.")
  }

  @Test func whilePlusIsOfferedThePlanSaysWhatItOpens() {
    let free = Fixtures.home()
    #expect(TiersCopy.plan(free) == TiersCopy.freePlan)
    #expect(TiersCopy.pickLine(free) == TiersCopy.freeLine)
    #expect(TiersCopy.packHeader(free.packs[0], home: free) == TiersCopy.freeHeader)
    let locked = Fixtures.home(past: Fixtures.pastDinners, newGame: "locked")
    #expect(TiersCopy.plan(locked) == TiersCopy.plusPlan)
    #expect(TiersCopy.plan(Fixtures.home(newGame: "plus")) == TiersCopy.plusThemes)
  }

  @Test func voiceOverReadsEachCardAndRow() {
    let pizza = TierCard(id: "pizza", word: "Pizza")
    let ramen = TierCard(id: "ramen", word: "Ramen")
    #expect(TiersCopy.cardLabel(pizza, row: .a) == "Pizza, in row A")
    #expect(TiersCopy.cardLabel(ramen, row: nil) == "Ramen, not placed")
    #expect(TiersCopy.rowLabel(.s, cards: [pizza, ramen]) == "Row S, 2 cards: Pizza, Ramen")
    #expect(TiersCopy.rowLabel(.d, cards: []) == "Row D, no cards")
    #expect(TiersCopy.moveTo(.c) == "Move to C")
  }

  @Test func theCaptionUnderASmallBoardNamesThePartnerOrSaysYourPartner() {
    #expect(TiersCopy.pictureCaption(TiersCopy.fallbackPartner) == "Your partner")
    #expect(TiersCopy.pictureCaption("mia") == "Mia")
  }

  @Test func guessesNameCardsAndRowsNeverAPerson() {
    let result = GuessResult(card: "salad", guessed: .b, actual: .d, right: false)
    #expect(
      TiersCopy.myGuess(result, word: "Salad", partner: "Mia")
        == "Salad: you said B, Mia put it in D.")
    #expect(TiersCopy.myGuesses([result]) == "Your guesses: 0 of 1 right")
    #expect(TiersCopy.partnerGuesses([result], partner: "Mia") == "Mia's guesses: 0 of 1 right")
    #expect(
      TiersCopy.partnerGuesses([result], partner: TiersCopy.fallbackPartner)
        == "Your partner's guesses: 0 of 1 right")
    #expect(TiersCopy.guessTitle(partner: "Mia") == "Guess Mia's list")
  }
}
