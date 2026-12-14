import Foundation
import Testing

@testable import TiersInterface

private typealias Fixtures = TiersFixtures

private let game = Fixtures.game()
private let ranked = Fixtures.game(mine: Fixtures.rankedMine)
private let opened = Fixtures.game(
  mine: Fixtures.rankedMine, partner: "ranked", state: "open", result: Fixtures.openResult)
private let home = Fixtures.home()

private let allEvents: [TiersMachine.Event] = [
  .appeared, .loaded(home), .closed, .loadFailed, .opened, .newGameTapped, .themeChosen("dinners"),
  .started(game), .rankTapped, .board(.pick("pizza")), .board(.drop("pizza", .s, index: 0)),
  .rankingDone,
  .guessed(card: "pizza", row: .s), .guessesDone, .guessesSkipped, .saved(ranked),
  .changeListTapped, .pastTapped("game-0"), .gameLoaded(opened), .dropTapped, .dropped(home),
  .ownThemeTapped(.library), .libraryLoaded(Fixtures.library), .libraryFailed,
  .templateChosen("dinners"),
  .draft(.title("Brunch")), .photoPicked(card: "pizza", Data([1])),
  .photoUploaded(card: "pizza", key: "pairs/p/notes/a.jpg"), .saveThemeTapped, .themeSaved(home),
  .deleteThemeTapped, .togetherTapped, .togetherSaveTapped, .togetherSaved(opened),
  .backTapped, .dismissed, .sendFailed(.unavailable),
  .draftRestored(RankingDraft(game: "game-1", ranking: ["pizza": .s])),
]

private func shown(_ screen: TiersScreen, home: TiersHome = home) -> TiersMachine.State {
  .shown(TiersShown(home: home, screen: screen))
}

private func complete(_ game: TierGame) -> TierBoard {
  var board = TiersMachine.board(game)
  for (index, id) in Fixtures.cards.enumerated() {
    board.place(id, in: TierRow.allCases[index % TierRow.allCases.count])
  }
  return board
}

@Suite struct TiersMachineTests {
  @Test func itLoadsOnceAndShowsTheServersAnswer() {
    let (loading, outputs) = TiersMachine.transition(.idle, .appeared)
    #expect(loading == .loading)
    #expect(outputs == [.load])
    #expect(TiersMachine.transition(.loading, .loaded(home)).0 == shown(.overview))
    #expect(TiersMachine.transition(.loading, .closed).0 == .closed)
    #expect(TiersMachine.transition(.loading, .loadFailed).0 == .failed)
  }

  @Test func aGameBeingRankedOpensAtThisPhonesPlaceInIt() {
    let toRank = Fixtures.home(current: Fixtures.gameJSON(), newGame: "busy")
    let rankedHome = Fixtures.home(
      current: Fixtures.gameJSON(mine: Fixtures.rankedMine), newGame: "busy")
    let toRankGame = toRank.current!
    let rankedGame = rankedHome.current!
    #expect(
      TiersMachine.transition(.loading, .loaded(toRank)).0
        == shown(.ranking(toRankGame, TiersMachine.board(toRankGame)), home: toRank))
    #expect(
      TiersMachine.transition(.loading, .loaded(rankedHome)).0
        == shown(.waiting(rankedGame), home: rankedHome))
  }

  @Test func beforeAnythingIsShownOnlyAppearedCounts() {
    for state in [TiersMachine.State.idle, .closed, .failed] {
      for event in allEvents where event != .appeared {
        #expect(TiersMachine.transition(state, event) == (state, []), "\(state) \(event)")
      }
    }
    for event in allEvents where ![.loaded(home), .closed, .loadFailed].contains(event) {
      #expect(TiersMachine.transition(.loading, event) == (.loading, []), "\(event)")
    }
  }

  @Test func openingGoesToWhereThisPhoneStands() {
    let starting = Fixtures.home(current: Fixtures.gameJSON(), newGame: "busy")
    #expect(
      TiersMachine.transition(shown(.overview, home: starting), .opened).0
        == shown(.ranking(game, TiersMachine.board(game)), home: starting))
    let waiting = Fixtures.home(
      current: Fixtures.gameJSON(mine: Fixtures.rankedMine), newGame: "busy")
    #expect(
      TiersMachine.transition(shown(.overview, home: waiting), .opened).0
        == shown(.waiting(ranked), home: waiting))
    #expect(TiersMachine.transition(shown(.themes), .opened).0 == shown(.overview))
  }

  @Test func aNewGameStartsOnlyOnAThemeThePairMayPlay() {
    let themes = TiersMachine.transition(shown(.overview), .newGameTapped).0
    #expect(themes == shown(.themes))
    #expect(TiersMachine.transition(themes, .themeChosen("gifts")) == (themes, []))
    let (sending, outputs) = TiersMachine.transition(themes, .themeChosen("dinners"))
    #expect(sending == .sending(TiersShown(home: home, screen: .themes)))
    #expect(outputs == [.start("dinners")])
    let locked = Fixtures.home(past: Fixtures.pastDinners, newGame: "locked")
    #expect(
      TiersMachine.transition(shown(.overview, home: locked), .newGameTapped)
        == (shown(.overview, home: locked), []))
  }

  @Test func theOverviewStartsAReadyThemeInOneTap() {
    let overview = TiersMachine.State.shown(TiersShown(home: home))
    let (sending, outputs) = TiersMachine.transition(overview, .themeChosen("dinners"))
    #expect(outputs == [.start("dinners")])
    #expect(sending == .sending(TiersShown(home: home)))
    #expect(TiersMachine.transition(overview, .themeChosen("gifts")) == (overview, []))
  }

  @Test func aStartedGameIsRankedAtOnce() {
    let sending = TiersMachine.State.sending(TiersShown(home: home, screen: .themes))
    let (next, outputs) = TiersMachine.transition(sending, .started(game))
    #expect(next == shown(.ranking(game, TiersMachine.board(game))))
    #expect(outputs == [.load])
  }

  @Test func rankingNeedsEveryCardThenGuessingSendsTheList() {
    let empty = shown(.ranking(game, TiersMachine.board(game)))
    #expect(TiersMachine.transition(empty, .rankingDone) == (empty, []))

    let board = complete(game)
    let guessing = TiersMachine.transition(shown(.ranking(game, board)), .rankingDone).0
    #expect(guessing == shown(.guessing(game, board, [:])))

    let guessed = TiersMachine.transition(guessing, .guessed(card: "pizza", row: .a)).0
    #expect(
      TiersMachine.transition(guessed, .guessed(card: "salad", row: .a)) == (guessed, []),
      "salad is not one of the game's guess cards")
    let (sending, outputs) = TiersMachine.transition(guessed, .guessesDone)
    #expect(
      sending == .sending(TiersShown(home: home, screen: .guessing(game, board, ["pizza": .a]))))
    #expect(
      outputs == [
        .save(
          SaveTierListRequest(
            game: "game-1", ranking: board.rows, guesses: [TierGuess(card: "pizza", row: .a)]))
      ])
    let skipped = TiersMachine.transition(guessed, .guessesSkipped).1
    #expect(
      skipped == [.save(SaveTierListRequest(game: "game-1", ranking: board.rows, guesses: []))])
  }

  @Test func aKeptDraftFillsOnlyAnEmptyBoardOfItsGame() {
    let empty = shown(.ranking(game, TiersMachine.board(game)))
    let draft = RankingDraft(game: "game-1", ranking: ["pizza": .s])
    let restored = TiersMachine.transition(empty, .draftRestored(draft))
    let board = TierBoard(cards: game.theme.cards, rows: ["pizza": .s])
    #expect(restored == (shown(.ranking(game, board)), []))
    #expect(RankingDraft.of(restored.0.shown?.screen) == draft)

    let other = RankingDraft(game: "game-2", ranking: ["pizza": .s])
    #expect(TiersMachine.transition(empty, .draftRestored(other)) == (empty, []))
    let started = shown(.ranking(game, board))
    let later = RankingDraft(game: "game-1", ranking: ["pizza": .d])
    #expect(TiersMachine.transition(started, .draftRestored(later)) == (started, []))
    #expect(TiersMachine.transition(shown(.overview), .draftRestored(draft)).1.isEmpty)
    #expect(RankingDraft.of(.overview) == nil)
  }

  @Test func aSavedListWaitsOrOpensSideBySide() {
    let sending = TiersMachine.State.sending(TiersShown(home: home, screen: .themes))
    #expect(TiersMachine.transition(sending, .saved(ranked)) == (shown(.waiting(ranked)), [.load]))
    #expect(
      TiersMachine.transition(sending, .saved(opened)) == (shown(.sideBySide(opened)), [.load]))
  }

  @Test func aFailedSendKeepsThePageOrReadsAgain() {
    let board = complete(game)
    let page = TiersShown(home: home, screen: .guessing(game, board, ["pizza": .s]))
    let (kept, none) = TiersMachine.transition(.sending(page), .sendFailed(.unavailable))
    #expect(
      kept == .shown(TiersShown(home: home, screen: page.screen, failure: .unavailable)))
    #expect(none.isEmpty)
    let (stale, reload) = TiersMachine.transition(.sending(page), .sendFailed(.stale))
    #expect(stale == .shown(TiersShown(home: home, screen: .overview, failure: .stale)))
    #expect(reload == [.load])
  }

  @Test func whileSendingNothingElseIsTaken() {
    let page = TiersShown(home: home, screen: .themes)
    let answers: [TiersMachine.Event] = [
      .started(game), .saved(ranked), .gameLoaded(opened), .dropped(home),
      .sendFailed(.unavailable), .loaded(home), .closed, .libraryLoaded(Fixtures.library),
      .photoUploaded(card: "pizza", key: "pairs/p/notes/a.jpg"), .themeSaved(home),
      .togetherSaved(opened),
    ]
    for event in allEvents where !answers.contains(event) {
      #expect(TiersMachine.transition(.sending(page), event) == (.sending(page), []), "\(event)")
    }
  }

  @Test func theStarterDropsAGameBeforeItOpens() {
    let mine = Fixtures.home(current: Fixtures.gameJSON(), newGame: "busy")
    let (sending, outputs) = TiersMachine.transition(shown(.overview, home: mine), .dropTapped)
    #expect(outputs == [.drop("game-1")])
    #expect(TiersMachine.transition(sending, .dropped(home)) == (shown(.overview), []))

    let theirs = Fixtures.home(current: Fixtures.gameJSON(startedBy: "partner"), newGame: "busy")
    #expect(
      TiersMachine.transition(shown(.overview, home: theirs), .dropTapped)
        == (shown(.overview, home: theirs), []))
  }

  @Test func aPastGameOpensSideBySide() {
    let (sending, outputs) = TiersMachine.transition(shown(.overview), .pastTapped("game-0"))
    #expect(outputs == [.game("game-0")])
    #expect(
      TiersMachine.transition(sending, .gameLoaded(opened)) == (shown(.sideBySide(opened)), []))
  }

  @Test func backAndDismissReturnToTheOverview() {
    let board = complete(game)
    #expect(
      TiersMachine.transition(shown(.guessing(game, board, [:])), .backTapped).0
        == shown(.ranking(game, board)))
    #expect(TiersMachine.transition(shown(.waiting(ranked)), .backTapped).0 == shown(.overview))
    #expect(TiersMachine.transition(shown(.overview), .backTapped) == (shown(.overview), []))
    #expect(TiersMachine.transition(shown(.sideBySide(opened)), .dismissed).0 == shown(.overview))
  }

  @Test func theListChangesUntilThePartnerFinishes() {
    let changing = TiersMachine.transition(shown(.waiting(ranked)), .changeListTapped).0
    #expect(changing == shown(.ranking(ranked, TiersMachine.board(ranked))))
    #expect(TiersMachine.board(ranked).isComplete)
  }
}
