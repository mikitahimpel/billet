import BilletKit
import Foundation

/// Why a tier lists request didn't go through.
public enum TiersFailure: Error, Equatable, Sendable {
  /// The game changed meanwhile (the partner finished, moved a card, or another game is open):
  /// read again.
  case stale
  /// A new game, this theme, an own theme or the shared list needs Plus.
  case needsPlus
  /// The network or the server; trying again is safe.
  case unavailable
}

/// The page the tier lists sheet shows.
public enum TiersScreen: Equatable, Sendable {
  /// The game going on, a new game, and the past games.
  case overview
  /// Ready themes by pack, the pair's own themes, and "Make your own".
  case themes
  /// "Make it yours": the ready themes to start an own theme from.
  case templates
  case makeTheme(ThemeDraft)
  case ranking(TierGame, TierBoard)
  /// The board as ranked, and the rows guessed so far by card.
  case guessing(TierGame, TierBoard, Ranking)
  /// My list is in; the partner's isn't.
  case waiting(TierGame)
  case sideBySide(TierGame)
  /// "One list for both": the board, and the version it was read at.
  case together(TierGame, TierBoard, version: Int)
}

/// What the card and the sheet show: the server's answer, the page, the card library once read,
/// and what the last request ran into, shown until the next one.
public struct TiersShown: Equatable, Sendable {
  public var home: TiersHome
  public var screen: TiersScreen
  public var library: TierLibrary?
  public var failure: TiersFailure?

  public init(
    home: TiersHome, screen: TiersScreen = .overview, library: TierLibrary? = nil,
    failure: TiersFailure? = nil
  ) {
    self.home = home
    self.screen = screen
    self.library = library
    self.failure = failure
  }
}

/// The places this phone gave a game's cards before sending its list.
public struct RankingDraft: Codable, Equatable, Sendable {
  public let game: String
  public let ranking: Ranking

  public init(game: String, ranking: Ranking) {
    self.game = game
    self.ranking = ranking
  }

  /// What the screen holds to keep: the board while ranking, else nil.
  public static func of(_ screen: TiersScreen?) -> RankingDraft? {
    guard case .ranking(let game, let board)? = screen else { return nil }
    return RankingDraft(game: game.id, ranking: board.rows)
  }
}

/// A move on a board, while ranking or making one list together.
public enum BoardMove: Equatable, Sendable {
  /// A VoiceOver action: the card into a row, or back to "Still to place" with nil.
  case place(String, TierRow?)
  /// A drop: the card into a row, or back to "Still to place", before the card at `index`.
  case drop(String, TierRow?, index: Int)
  case pick(String)
  case tapRow(TierRow)
  case tapUnplaced
}

/// Where making an own theme begins.
public enum OwnThemeStart: Equatable, Sendable {
  case templates
  case library
  /// A change to one of the pair's themes, by id.
  case edit(String)
}

/// A change to the own theme being made.
public enum DraftEdit: Equatable, Sendable {
  case title(String)
  case emoji(String)
  /// Ticks a library card, or unticks it.
  case toggle(TierCard)
  case remove(String)
  case rename(String, String)
  case addCard(String)
  case removePhoto(String)
}

/// Tier lists in the Us tab and its sheet (docs/tier-lists.md). The server decides whether they
/// show at all: until it answers, nothing is drawn, and a 404 keeps them `closed`.
public enum TiersMachine: Machine {
  public enum State: Equatable, Sendable {
    case idle
    case loading
    /// The server keeps tier lists closed to this phone: nothing shows.
    case closed
    /// The first load failed; the card offers to try again.
    case failed
    case shown(TiersShown)
    /// A request is out; the page stays as it was.
    case sending(TiersShown)

    public static let initial = State.idle

    public var shown: TiersShown? {
      switch self {
      case .shown(let shown), .sending(let shown): shown
      case .idle, .loading, .closed, .failed: nil
      }
    }
  }

  public enum Event: Equatable, Sendable {
    /// The Us tab came up, or Plus or the pair may have changed: read again.
    case appeared
    case loaded(TiersHome)
    case closed
    case loadFailed
    /// The card or the play line opened the sheet: its first page.
    case opened
    case newGameTapped
    case themeChosen(String)
    case started(TierGame)
    case rankTapped
    case board(BoardMove)
    case rankingDone
    case guessed(card: String, row: TierRow)
    case guessesDone
    case guessesSkipped
    case saved(TierGame)
    case changeListTapped
    case pastTapped(String)
    case gameLoaded(TierGame)
    case dropTapped
    case dropped(TiersHome)
    case ownThemeTapped(OwnThemeStart)
    case libraryLoaded(TierLibrary)
    case libraryFailed
    case templateChosen(String)
    case draft(DraftEdit)
    case photoPicked(card: String, Data)
    case photoUploaded(card: String, key: String)
    case saveThemeTapped
    case themeSaved(TiersHome)
    case deleteThemeTapped
    case togetherTapped
    case togetherSaveTapped
    case togetherSaved(TierGame)
    case backTapped
    /// The sheet went down.
    case dismissed
    case sendFailed(TiersFailure)
    /// This phone's unsent places for a game, kept across a quit; laid on its board only while the
    /// board is still empty.
    case draftRestored(RankingDraft)
  }

  public enum Output: Equatable, Sendable {
    case load
    case start(String)
    case save(SaveTierListRequest)
    case game(String)
    case drop(String)
    case library
    case upload(card: String, Data)
    case saveTheme(SaveOwnThemeRequest)
    case deleteTheme(String)
    case saveTogether(SaveTogetherRequest)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .idle, .closed, .failed:
      switch event {
      case .appeared: return (.loading, [.load])
      // Rejected: nothing is shown to act on.
      case .loaded, .closed, .loadFailed, .opened, .newGameTapped, .themeChosen, .started,
        .rankTapped, .board, .rankingDone, .guessed, .guessesDone, .guessesSkipped, .saved,
        .changeListTapped, .pastTapped, .gameLoaded, .dropTapped, .dropped, .ownThemeTapped,
        .libraryLoaded, .libraryFailed, .templateChosen, .draft, .photoPicked, .photoUploaded,
        .saveThemeTapped, .themeSaved, .deleteThemeTapped, .togetherTapped, .togetherSaveTapped,
        .togetherSaved,
        .backTapped, .dismissed, .sendFailed, .draftRestored:
        return (state, [])
      }

    case .loading:
      switch event {
      case .loaded(let home): return (.shown(TiersShown(home: home, screen: firstPage(home))), [])
      case .closed: return (.closed, [])
      case .loadFailed: return (.failed, [])
      // Rejected: one load at a time, and nothing is shown while it is out.
      case .appeared, .opened, .newGameTapped, .themeChosen, .started, .rankTapped, .board,
        .rankingDone, .guessed, .guessesDone, .guessesSkipped, .saved, .changeListTapped,
        .pastTapped, .gameLoaded, .dropTapped, .dropped, .ownThemeTapped, .libraryLoaded,
        .libraryFailed, .templateChosen, .draft, .photoPicked, .photoUploaded, .saveThemeTapped,
        .themeSaved,
        .deleteThemeTapped, .togetherTapped, .togetherSaveTapped, .togetherSaved, .backTapped,
        .dismissed, .sendFailed, .draftRestored:
        return (state, [])
      }

    case .shown(let shown):
      return onShown(shown, event)

    case .sending(let shown):
      return onSending(shown, event)
    }
  }

  private static func onShown(_ shown: TiersShown, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (.shown(shown), [])
    var next = shown
    next.failure = nil
    switch event {
    case .appeared:
      return (.shown(shown), [.load])
    case .loaded(let home):
      var kept = shown
      kept.home = home
      return (.shown(kept), [])
    case .closed:
      return (.closed, [])
    case .opened:
      next.screen = entry(shown.home)
      return (.shown(next), [])
    case .newGameTapped:
      guard isBrowsing(shown.screen), canStartAny(shown.home) else { return unchanged }
      next.screen = .themes
      return (.shown(next), [])
    case .themeChosen(let slug):
      // The overview offers the ready themes too, so a first game is one tap from the sheet.
      let offersThemes = shown.screen == .themes || shown.screen == .overview
      guard offersThemes, shown.home.canStart(slug) else { return unchanged }
      return (.sending(next), [.start(slug)])
    case .rankTapped:
      guard let game = shown.home.current, game.state == .ranking else { return unchanged }
      next.screen = .ranking(game, board(game))
      return (.shown(next), [])
    case .board(let move):
      return onBoard(shown, move) ?? unchanged
    case .rankingDone:
      guard case .ranking(let game, let board) = shown.screen, board.isComplete else {
        return unchanged
      }
      next.screen = .guessing(game, board, guessesOf(game))
      return (.shown(next), [])
    case .guessed(let card, let row):
      guard case .guessing(let game, let board, var guesses) = shown.screen,
        game.guessCards.contains(card)
      else { return unchanged }
      guesses[card] = row
      next.screen = .guessing(game, board, guesses)
      return (.shown(next), [])
    case .guessesDone, .guessesSkipped:
      guard case .guessing(let game, let board, let guesses) = shown.screen else {
        return unchanged
      }
      let kept = event == .guessesDone ? guesses : [:]
      return (.sending(next), [.save(request(game, board, kept))])
    case .changeListTapped:
      guard case .waiting(let game) = shown.screen, game.state == .ranking else {
        return unchanged
      }
      next.screen = .ranking(game, board(game))
      return (.shown(next), [])
    case .pastTapped(let id):
      guard isBrowsing(shown.screen) else { return unchanged }
      return (.sending(next), [.game(id)])
    case .dropTapped:
      guard let game = droppable(shown) else { return unchanged }
      return (.sending(next), [.drop(game.id)])
    case .ownThemeTapped(let start):
      return onOwnTheme(shown, start) ?? unchanged
    case .libraryLoaded(let library):
      next.library = library
      return (.shown(next), [])
    case .libraryFailed:
      guard shown.library == nil else { return unchanged }
      switch shown.screen {
      case .templates, .makeTheme:
        next.screen = .themes
        next.failure = .unavailable
        return (.shown(next), [])
      case .overview, .themes, .ranking, .guessing, .waiting, .sideBySide, .together:
        return unchanged
      }
    case .templateChosen(let slug):
      guard shown.screen == .templates,
        let template = shown.library?.templates.first(where: { $0.slug == slug })
      else { return unchanged }
      next.screen = .makeTheme(.template(template))
      return (.shown(next), [])
    case .draft(let edit):
      guard case .makeTheme(var draft) = shown.screen else { return unchanged }
      apply(edit, to: &draft)
      next.screen = .makeTheme(draft)
      return (.shown(next), [])
    case .photoPicked(let card, let data):
      guard case .makeTheme(let draft) = shown.screen, draft.contains(card) else {
        return unchanged
      }
      return (.sending(next), [.upload(card: card, data)])
    case .saveThemeTapped:
      guard case .makeTheme(let draft) = shown.screen, draft.problem == nil,
        shown.home.plus == .active
      else { return unchanged }
      return (.sending(next), [.saveTheme(draft.request)])
    case .deleteThemeTapped:
      guard case .makeTheme(let draft) = shown.screen, let id = draft.id else {
        return unchanged
      }
      return (.sending(next), [.deleteTheme(id)])
    case .togetherTapped:
      guard case .sideBySide(let game) = shown.screen, shown.home.plus == .active,
        let start = togetherStart(game)
      else { return unchanged }
      next.screen = .together(
        game, TierBoard(cards: game.theme.cards, rows: start),
        version: game.together?.version ?? 0)
      return (.shown(next), [])
    case .togetherSaveTapped:
      guard case .together(let game, let board, let version) = shown.screen, board.isComplete
      else { return unchanged }
      let request = SaveTogetherRequest(game: game.id, ranking: board.rows, version: version)
      return (.sending(next), [.saveTogether(request)])
    case .backTapped:
      guard let back = back(from: shown.screen) else { return unchanged }
      next.screen = back
      return (.shown(next), [])
    case .dismissed:
      next.screen = .overview
      return (.shown(next), [])
    case .draftRestored(let draft):
      guard case .ranking(let game, let board) = shown.screen, game.id == draft.game,
        board.placedCount == 0
      else { return unchanged }
      next.screen = .ranking(game, TierBoard(cards: game.theme.cards, rows: draft.ranking))
      return (.shown(next), [])
    // Rejected: no request is out, and a failed load keeps what is shown.
    case .loadFailed, .started, .saved, .gameLoaded, .dropped, .photoUploaded, .themeSaved,
      .togetherSaved, .sendFailed:
      return unchanged
    }
  }

  private static func onSending(_ shown: TiersShown, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (.sending(shown), [])
    var next = shown
    switch event {
    case .started(let game):
      next.screen = .ranking(game, board(game))
      return (.shown(next), [.load])
    case .saved(let game):
      next.screen = game.state == .open ? .sideBySide(game) : .waiting(game)
      return (.shown(next), [.load])
    case .gameLoaded(let game):
      next.screen = .sideBySide(game)
      return (.shown(next), [])
    case .dropped(let home):
      next.home = home
      next.screen = .overview
      return (.shown(next), [])
    case .photoUploaded(let card, let key):
      guard case .makeTheme(var draft) = shown.screen else { return (.shown(next), []) }
      draft.setPicture(.photo(key), of: card)
      next.screen = .makeTheme(draft)
      return (.shown(next), [])
    case .themeSaved(let home):
      next.home = home
      next.screen = .themes
      return (.shown(next), [])
    case .togetherSaved(let game):
      next.screen = .sideBySide(game)
      return (.shown(next), [])
    case .libraryLoaded(let library):
      next.library = library
      return (.sending(next), [])
    case .libraryFailed:
      return unchanged
    case .sendFailed(.unavailable):
      // The page stays as it was, every placed card, guess and edit kept, so sending again is one
      // tap.
      next.failure = .unavailable
      return (.shown(next), [])
    case .sendFailed(let failure):
      next.failure = failure
      next.screen = staleScreen(shown.screen)
      return (.shown(next), [.load])
    case .loaded(let home):
      next.home = home
      return (.sending(next), [])
    case .closed:
      return (.closed, [])
    // Rejected: one request at a time.
    case .appeared, .loadFailed, .opened, .newGameTapped, .themeChosen, .rankTapped, .board,
      .rankingDone, .guessed, .guessesDone, .guessesSkipped, .changeListTapped, .pastTapped,
      .dropTapped, .ownThemeTapped, .templateChosen, .draft, .photoPicked, .saveThemeTapped,
      .deleteThemeTapped, .togetherTapped, .togetherSaveTapped, .backTapped, .dismissed,
      .draftRestored:
      return unchanged
    }
  }

  private static func onBoard(_ shown: TiersShown, _ move: BoardMove) -> (State, [Output])? {
    var next = shown
    next.failure = nil
    switch shown.screen {
    case .ranking(let game, var board):
      apply(move, to: &board)
      next.screen = .ranking(game, board)
    case .together(let game, var board, let version):
      apply(move, to: &board)
      next.screen = .together(game, board, version: version)
    case .overview, .themes, .templates, .makeTheme, .guessing, .waiting, .sideBySide:
      return nil
    }
    return (.shown(next), [])
  }

  private static func onOwnTheme(_ shown: TiersShown, _ start: OwnThemeStart) -> (
    State, [Output]
  )? {
    guard shown.screen == .themes, shown.home.plus == .active else { return nil }
    var next = shown
    next.failure = nil
    let read: [Output] = shown.library == nil ? [.library] : []
    switch start {
    case .templates:
      next.screen = .templates
      return (.shown(next), read)
    case .library:
      next.screen = .makeTheme(.library)
      return (.shown(next), read)
    case .edit(let id):
      guard let theme = shown.home.ownThemes.first(where: { $0.id == id }) else { return nil }
      next.screen = .makeTheme(.editing(theme))
      return (.shown(next), [])
    }
  }

  /// The sheet's first page: the game going on, where this phone stands in it, else the overview.
  public static func entry(_ home: TiersHome) -> TiersScreen {
    guard let game = home.current else { return .overview }
    return game.mine == nil ? .ranking(game, board(game)) : .waiting(game)
  }

  /// Where the sheet opens: straight on a game still being ranked, at this phone's place in it,
  /// rather than on an overview that would only hold that game's card.
  static func firstPage(_ home: TiersHome) -> TiersScreen {
    guard let game = home.current, game.state == .ranking else { return .overview }
    return entry(home)
  }

  public static func board(_ game: TierGame) -> TierBoard {
    TierBoard(cards: game.theme.cards, rows: game.mine?.ranking ?? [:])
  }

  /// Where the shared list starts: as last saved, else between both lists. Nil before both are in.
  public static func togetherStart(_ game: TierGame) -> Ranking? {
    if let together = game.together { return together.ranking }
    guard let mine = game.mine?.ranking, let partner = game.result?.partner else { return nil }
    return middleRanking(mine, partner)
  }

  /// The one who started a game may drop it until it opens.
  public static func droppable(_ shown: TiersShown) -> TierGame? {
    guard let game = shown.home.current, game.startedBy == .me, game.state == .ranking else {
      return nil
    }
    switch shown.screen {
    case .overview, .waiting, .ranking: return game
    case .themes, .templates, .makeTheme, .guessing, .sideBySide, .together: return nil
    }
  }

  private static func canStartAny(_ home: TiersHome) -> Bool {
    switch home.newGame {
    case .free, .plus: true
    case .locked, .unpaired, .busy: false
    }
  }

  private static func isBrowsing(_ screen: TiersScreen) -> Bool {
    switch screen {
    case .overview, .sideBySide: true
    case .themes, .templates, .makeTheme, .ranking, .guessing, .waiting, .together: false
    }
  }

  private static func back(from screen: TiersScreen) -> TiersScreen? {
    switch screen {
    case .overview: nil
    case .guessing(let game, let board, _): .ranking(game, board)
    case .templates, .makeTheme: .themes
    case .together(let game, _, _): .sideBySide(game)
    case .themes, .ranking, .waiting, .sideBySide: .overview
    }
  }

  /// After a refused request: a refused shared list goes back to both lists, an own theme back to
  /// the themes, anything else to the overview; the read that follows shows what changed.
  private static func staleScreen(_ screen: TiersScreen) -> TiersScreen {
    switch screen {
    case .together(let game, _, _): .sideBySide(game)
    case .makeTheme, .templates: .themes
    case .overview, .themes, .ranking, .guessing, .waiting, .sideBySide: .overview
    }
  }

  private static func apply(_ move: BoardMove, to board: inout TierBoard) {
    switch move {
    case .place(let card, let row): board.place(card, in: row)
    case .drop(let card, let row, let index): board.place(card, in: row, at: index)
    case .pick(let card): board.pick(card)
    case .tapRow(let row): board.tapRow(row)
    case .tapUnplaced: board.tapUnplaced()
    }
  }

  private static func apply(_ edit: DraftEdit, to draft: inout ThemeDraft) {
    switch edit {
    case .title(let title): draft.title = title
    case .emoji(let emoji): draft.emoji = emoji
    case .toggle(let card): draft.toggle(card)
    case .remove(let card): draft.remove(card)
    case .rename(let card, let word): draft.rename(card, to: word)
    case .addCard(let word): draft.addCard(word)
    case .removePhoto(let card): draft.setPicture(nil, of: card)
    }
  }

  private static func guessesOf(_ game: TierGame) -> Ranking {
    Dictionary((game.mine?.guesses ?? []).map { ($0.card, $0.row) }, uniquingKeysWith: { $1 })
  }

  private static func request(_ game: TierGame, _ board: TierBoard, _ guesses: Ranking)
    -> SaveTierListRequest
  {
    let kept = game.guessCards.compactMap { card in
      guesses[card].map { TierGuess(card: card, row: $0) }
    }
    return SaveTierListRequest(game: game.id, ranking: board.rows, guesses: kept)
  }
}
