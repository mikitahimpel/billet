import Foundation
import Testing

@testable import TiersInterface

private typealias Fixtures = TiersFixtures

private let plusHome = Fixtures.home(newGame: "plus", plus: "active", own: Fixtures.brunch)
private let offeredHome = Fixtures.home(own: Fixtures.brunch)

private func onThemes(_ home: TiersHome, library: TierLibrary? = nil) -> TiersMachine.State {
  .shown(TiersShown(home: home, screen: .themes, library: library))
}

private func card(_ id: String) -> TierCard { TierCard(id: id, word: id.capitalized) }

@Suite struct ThemeDraftTests {
  @Test func aDraftNeedsANameAndFourToTwentyCards() {
    var draft = ThemeDraft.library
    #expect(draft.problem == .noName)
    draft.title = "   "
    #expect(draft.problem == .noName)
    draft.title = String(repeating: "a", count: maxThemeTitleLength + 1)
    #expect(draft.problem == .nameTooLong)
    draft.title = " Brunch "
    #expect(draft.problem == .tooFewCards)
    for id in ["eggs", "toast", "juice", "waffles"] { draft.toggle(card(id)) }
    #expect(draft.problem == nil)
    #expect(draft.request.title == "Brunch")
    for index in 0..<17 { draft.addCard("Card \(index)") }
    #expect(draft.problem == .tooManyCards)
  }

  @Test func ticksToggleAndAddedCardsGetTheirOwnIds() {
    var draft = ThemeDraft.library
    draft.toggle(card("eggs"))
    draft.toggle(card("eggs"))
    #expect(draft.cards.isEmpty)
    draft.addCard("  Our cafe  ")
    draft.addCard("")
    draft.addCard("Market")
    #expect(draft.cards.map(\.word) == ["Our cafe", "Market"])
    #expect(Set(draft.cards.map(\.id)).count == 2)
  }

  @Test func renamingRemovingAndPhotosChangeOnlyThatCard() {
    var draft = ThemeDraft.template(Fixtures.library.templates[0])
    #expect(draft.from == .template)
    #expect(draft.cards.count == 4)
    draft.rename("pizza", to: String(repeating: "x", count: maxCardWordLength + 1))
    draft.title = "Dinners"
    #expect(draft.problem == .wordTooLong)
    draft.rename("pizza", to: "Slice")
    draft.setPicture(.photo("pairs/p/notes/a.jpg"), of: "ramen")
    #expect(draft.cards[1].picture?.photoKey == "pairs/p/notes/a.jpg")
    draft.remove("tacos")
    #expect(draft.cards.map(\.word) == ["Slice", "Ramen", "Salad"])
  }

  @Test func editingKeepsTheThemesIdForTheSave() throws {
    let own = try #require(plusHome.ownThemes.first)
    let draft = ThemeDraft.editing(own)
    #expect(draft.request.id == "own-1")
    #expect(draft.cards[1].picture?.photoKey == "pairs/p/notes/a.jpg")
  }

  @Test func theSaveSendsANullIdForANewTheme() throws {
    var draft = ThemeDraft.template(Fixtures.library.templates[0])
    draft.title = "Mine"
    let json = String(decoding: try JSONEncoder().encode(draft.request), as: UTF8.self)
    #expect(json.contains(#""id":null"#))
    #expect(json.contains(#""from":"template""#))
  }

  @Test func theLibrarySuggestsShelvesByTheNamesWords() {
    #expect(Fixtures.library.suggested(for: "Summer trips").map(\.id) == ["trips", "seasons"])
    #expect(Fixtures.library.suggested(for: "Qwerty").isEmpty)
  }
}

@Suite struct TiersOwnThemeMachineTests {
  @Test func makingOneNeedsPlusAndReadsTheLibraryOnce() {
    let (offered, none) = TiersMachine.transition(
      onThemes(offeredHome), .ownThemeTapped(.library))
    #expect(offered == onThemes(offeredHome))
    #expect(none.isEmpty)

    let (state, outputs) = TiersMachine.transition(onThemes(plusHome), .ownThemeTapped(.library))
    #expect(state.shown?.screen == .makeTheme(.library))
    #expect(outputs == [.library])

    let read = onThemes(plusHome, library: Fixtures.library)
    let (_, again) = TiersMachine.transition(read, .ownThemeTapped(.templates))
    #expect(again.isEmpty)
  }

  @Test func aLibraryThatCantBeReadGoesBackToTheThemes() {
    let waiting = TiersMachine.transition(onThemes(plusHome), .ownThemeTapped(.templates)).0
    let (state, _) = TiersMachine.transition(waiting, .libraryFailed)
    #expect(state.shown?.screen == .themes)
    #expect(state.shown?.failure == .unavailable)
  }

  @Test func aTemplateStartsTheDraftFromItsCards() {
    let (templates, _) = TiersMachine.transition(
      onThemes(plusHome, library: Fixtures.library), .ownThemeTapped(.templates))
    #expect(templates.shown?.screen == .templates)
    let (draft, _) = TiersMachine.transition(templates, .templateChosen("dinners"))
    guard case .makeTheme(let made) = draft.shown?.screen else {
      Issue.record("expected the editor")
      return
    }
    #expect(made.cards.count == 4)
    let (unknown, _) = TiersMachine.transition(templates, .templateChosen("nope"))
    #expect(unknown == templates)
  }

  @Test func editsSaveAndTheSavedHomeReturnsToTheThemes() {
    var state = onThemes(plusHome, library: Fixtures.library)
    state = TiersMachine.transition(state, .ownThemeTapped(.library)).0
    let (blocked, nothing) = TiersMachine.transition(state, .saveThemeTapped)
    #expect(blocked == state)
    #expect(nothing.isEmpty)

    state = TiersMachine.transition(state, .draft(.title("Brunch"))).0
    for id in ["eggs", "toast", "juice", "waffles"] {
      state = TiersMachine.transition(state, .draft(.toggle(card(id)))).0
    }
    let (sending, outputs) = TiersMachine.transition(state, .saveThemeTapped)
    guard case .saveTheme(let request) = outputs.first else {
      Issue.record("expected a save")
      return
    }
    #expect(request.id == nil)
    #expect(request.from == .library)
    #expect(request.cards.count == 4)

    let (saved, _) = TiersMachine.transition(sending, .themeSaved(plusHome))
    #expect(saved.shown?.screen == .themes)
  }

  @Test func aPhotoUploadsThenSitsOnItsCard() {
    var state = onThemes(plusHome)
    state = TiersMachine.transition(state, .ownThemeTapped(.edit("own-1"))).0
    let (uploading, outputs) = TiersMachine.transition(
      state, .photoPicked(card: "eggs", Data([1, 2])))
    #expect(outputs == [.upload(card: "eggs", Data([1, 2]))])
    let (_, notACard) = TiersMachine.transition(state, .photoPicked(card: "nope", Data([1])))
    #expect(notACard.isEmpty)

    let (done, _) = TiersMachine.transition(
      uploading, .photoUploaded(card: "eggs", key: "pairs/p/notes/b.jpg"))
    guard case .makeTheme(let draft) = done.shown?.screen else {
      Issue.record("expected the editor")
      return
    }
    #expect(draft.cards[0].picture?.photoKey == "pairs/p/notes/b.jpg")

    let removed = TiersMachine.transition(done, .draft(.removePhoto("eggs"))).0
    guard case .makeTheme(let plain) = removed.shown?.screen else { return }
    #expect(plain.cards[0].picture == nil)
  }

  @Test func onlyAnOwnThemeIsDeletedAndAFailedUploadKeepsTheDraft() {
    let editing = TiersMachine.transition(onThemes(plusHome), .ownThemeTapped(.edit("own-1"))).0
    let (deleting, outputs) = TiersMachine.transition(editing, .deleteThemeTapped)
    #expect(outputs == [.deleteTheme("own-1")])
    let (deleted, _) = TiersMachine.transition(deleting, .themeSaved(plusHome))
    #expect(deleted.shown?.screen == .themes)

    let new = TiersMachine.transition(
      onThemes(plusHome, library: Fixtures.library), .ownThemeTapped(.library)
    ).0
    #expect(TiersMachine.transition(new, .deleteThemeTapped).1.isEmpty)

    let uploading = TiersMachine.transition(editing, .photoPicked(card: "eggs", Data([1]))).0
    let (failed, _) = TiersMachine.transition(uploading, .sendFailed(.unavailable))
    #expect(failed.shown?.screen == editing.shown?.screen)
    #expect(failed.shown?.failure == .unavailable)
  }

  @Test func anOwnThemeStartsAGameOnlyUnderPlus() {
    #expect(plusHome.canStart("own-1"))
    #expect(!offeredHome.canStart("own-1"))
  }

  @Test func backFromTheEditorIsTheThemes() {
    let editing = TiersMachine.transition(onThemes(plusHome), .ownThemeTapped(.edit("own-1"))).0
    #expect(TiersMachine.transition(editing, .backTapped).0.shown?.screen == .themes)
  }
}

@Suite struct TiersTogetherTests {
  private static let opened = Fixtures.game(
    mine: Fixtures.rankedMine, partner: "ranked", state: "open", result: Fixtures.openResult)

  private static let together =
    #"{"ranking":{"pizza":"a","ramen":"a","tacos":"a","salad":"a"},"#
    + #""version":3,"movedBy":"partner","movedAt":9}"#

  @Test func theMiddleRowRoundsTowardsTheHigherRow() {
    let middle = middleRanking(
      ["pizza": .s, "ramen": .a, "tacos": .b, "salad": .d],
      ["pizza": .s, "ramen": .c, "tacos": .b, "salad": .a, "extra": .d])
    #expect(middle == ["pizza": .s, "ramen": .b, "tacos": .b, "salad": .b])
  }

  @Test func itStartsBetweenBothListsUnderPlusOnly() {
    let side = TiersShown(home: plusHome, screen: .sideBySide(Self.opened))
    let (state, _) = TiersMachine.transition(.shown(side), .togetherTapped)
    guard case .together(_, let board, let version) = state.shown?.screen else {
      Issue.record("expected the shared board")
      return
    }
    #expect(version == 0)
    #expect(board.rows == ["pizza": .s, "ramen": .b, "tacos": .b, "salad": .b])

    let offered = TiersShown(home: offeredHome, screen: .sideBySide(Self.opened))
    #expect(TiersMachine.transition(.shown(offered), .togetherTapped).0 == .shown(offered))
  }

  @Test func aSavedListReopensWhereItWasLeft() {
    let game = Fixtures.game(
      mine: Fixtures.rankedMine, partner: "ranked", state: "open", result: Fixtures.openResult,
      together: Self.together)
    #expect(game.together?.movedBy == .partner)
    let side = TiersShown(home: plusHome, screen: .sideBySide(game))
    let (state, _) = TiersMachine.transition(.shown(side), .togetherTapped)
    guard case .together(_, let board, let version) = state.shown?.screen else { return }
    #expect(version == 3)
    #expect(board.rows["salad"] == .a)
  }

  @Test func movesSaveWithTheVersionReadAndAStaleSaveGoesBackToBothLists() {
    let side = TiersShown(home: plusHome, screen: .sideBySide(Self.opened))
    var state = TiersMachine.transition(.shown(side), .togetherTapped).0
    state = TiersMachine.transition(state, .board(.place("salad", .s))).0
    let (sending, outputs) = TiersMachine.transition(state, .togetherSaveTapped)
    #expect(
      outputs == [
        .saveTogether(
          SaveTogetherRequest(
            game: "game-1", ranking: ["pizza": .s, "ramen": .b, "tacos": .b, "salad": .s],
            version: 0))
      ])

    let (saved, _) = TiersMachine.transition(sending, .togetherSaved(Self.opened))
    #expect(saved.shown?.screen == .sideBySide(Self.opened))

    let (stale, reload) = TiersMachine.transition(sending, .sendFailed(.stale))
    #expect(stale.shown?.screen == .sideBySide(Self.opened))
    #expect(stale.shown?.failure == .stale)
    #expect(reload == [.load])
  }

  @Test func anUnplacedCardHoldsTheSaveAndBackIsBothLists() {
    let side = TiersShown(home: plusHome, screen: .sideBySide(Self.opened))
    var state = TiersMachine.transition(.shown(side), .togetherTapped).0
    state = TiersMachine.transition(state, .board(.place("salad", nil))).0
    #expect(TiersMachine.transition(state, .togetherSaveTapped).1.isEmpty)
    #expect(TiersMachine.transition(state, .backTapped).0.shown?.screen == .sideBySide(Self.opened))
  }
}
