import BilletKit
import Foundation

/// Why a tier lists request didn't go through.
public enum TiersFailure: Error, Equatable, Sendable {
  /// The game changed meanwhile (the partner finished, or another game is open): read again.
  case stale
  /// A new game, or this theme, needs Plus.
  case needsPlus
  /// The network or the server; trying again is safe.
  case unavailable
}

/// The page the tier lists sheet shows.
public enum TiersScreen: Equatable, Sendable {
  /// The game going on, a new game, and the past games.
  case overview
  case themes
  case ranking(TierGame, TierBoard)
  /// The board as ranked, and the rows guessed so far by card.
  case guessing(TierGame, TierBoard, Ranking)
  /// My list is in; the partner's isn't.
  case waiting(TierGame)
  case sideBySide(TierGame)
}

/// What the card and the sheet show: the server's answer, the page, and what the last request ran
/// into, shown until the next one.
public struct TiersShown: Equatable, Sendable {
  public var home: TiersHome
  public var screen: TiersScreen
  public var failure: TiersFailure?

  public init(home: TiersHome, screen: TiersScreen = .overview, failure: TiersFailure? = nil) {
    self.home = home
    self.screen = screen
    self.failure = failure
  }
}

/// A move on the board while ranking.
public enum BoardMove: Equatable, Sendable {
  /// A drop or a VoiceOver action: the card into a row, or back to "Still to place" with nil.
  case place(String, TierRow?)
  case pick(String)
  case tapRow(TierRow)
  case tapUnplaced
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
    /// A start, a save, a game or a drop is out; the page stays as it was.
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
    case backTapped
    /// The sheet went down.
    case dismissed
    case sendFailed(TiersFailure)
  }

  public enum Output: Equatable, Sendable {
    case load
    case start(String)
    case save(SaveTierListRequest)
    case game(String)
    case drop(String)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .idle, .closed, .failed:
      switch event {
      case .appeared: return (.loading, [.load])
      // Rejected: nothing is shown to act on.
      case .loaded, .closed, .loadFailed, .opened, .newGameTapped, .themeChosen, .started,
        .rankTapped, .board, .rankingDone, .guessed, .guessesDone, .guessesSkipped, .saved,
        .changeListTapped, .pastTapped, .gameLoaded, .dropTapped, .dropped, .backTapped,
        .dismissed, .sendFailed:
        return (state, [])
      }

    case .loading:
      switch event {
      case .loaded(let home): return (.shown(TiersShown(home: home)), [])
      case .closed: return (.closed, [])
      case .loadFailed: return (.failed, [])
      // Rejected: one load at a time, and nothing is shown while it is out.
      case .appeared, .opened, .newGameTapped, .themeChosen, .started, .rankTapped, .board,
        .rankingDone, .guessed, .guessesDone, .guessesSkipped, .saved, .changeListTapped,
        .pastTapped, .gameLoaded, .dropTapped, .dropped, .backTapped, .dismissed, .sendFailed:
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
    switch event {
    case .appeared:
      return (.shown(shown), [.load])
    case .loaded(let home):
      next.home = home
      return (.shown(next), [])
    case .closed:
      return (.closed, [])
    case .opened:
      next.screen = entry(shown.home)
      next.failure = nil
      return (.shown(next), [])
    case .newGameTapped:
      guard isBrowsing(shown.screen), canStartAny(shown.home) else { return unchanged }
      next.screen = .themes
      next.failure = nil
      return (.shown(next), [])
    case .themeChosen(let slug):
      guard shown.screen == .themes, shown.home.canStart(slug) else { return unchanged }
      next.failure = nil
      return (.sending(next), [.start(slug)])
    case .rankTapped:
      guard let game = shown.home.current, game.state == .ranking else { return unchanged }
      next.screen = .ranking(game, board(game))
      return (.shown(next), [])
    case .board(let move):
      guard case .ranking(let game, var board) = shown.screen else { return unchanged }
      apply(move, to: &board)
      next.screen = .ranking(game, board)
      return (.shown(next), [])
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
      next.failure = nil
      return (.sending(next), [.save(request(game, board, kept))])
    case .changeListTapped:
      guard case .waiting(let game) = shown.screen, game.state == .ranking else {
        return unchanged
      }
      next.screen = .ranking(game, board(game))
      return (.shown(next), [])
    case .pastTapped(let id):
      guard isBrowsing(shown.screen) else { return unchanged }
      next.failure = nil
      return (.sending(next), [.game(id)])
    case .dropTapped:
      guard let game = droppable(shown) else { return unchanged }
      next.failure = nil
      return (.sending(next), [.drop(game.id)])
    case .backTapped:
      guard let back = back(from: shown.screen) else { return unchanged }
      next.screen = back
      next.failure = nil
      return (.shown(next), [])
    case .dismissed:
      next.screen = .overview
      next.failure = nil
      return (.shown(next), [])
    // Rejected: no request is out, and a failed load keeps what is shown.
    case .loadFailed, .started, .saved, .gameLoaded, .dropped, .sendFailed:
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
    case .sendFailed(.unavailable):
      // The page stays as it was, every placed card and guess kept, so sending again is one tap.
      next.failure = .unavailable
      return (.shown(next), [])
    case .sendFailed(let failure):
      next.failure = failure
      next.screen = .overview
      return (.shown(next), [.load])
    case .loaded(let home):
      next.home = home
      return (.sending(next), [])
    case .closed:
      return (.closed, [])
    // Rejected: one request at a time.
    case .appeared, .loadFailed, .opened, .newGameTapped, .themeChosen, .rankTapped, .board,
      .rankingDone, .guessed, .guessesDone, .guessesSkipped, .changeListTapped, .pastTapped,
      .dropTapped, .backTapped, .dismissed:
      return unchanged
    }
  }

  /// The sheet's first page: the game going on, where this phone stands in it, else the overview.
  public static func entry(_ home: TiersHome) -> TiersScreen {
    guard let game = home.current else { return .overview }
    return game.mine == nil ? .ranking(game, board(game)) : .waiting(game)
  }

  public static func board(_ game: TierGame) -> TierBoard {
    TierBoard(cards: game.theme.cards, rows: game.mine?.ranking ?? [:])
  }

  /// The one who started a game may drop it until it opens.
  public static func droppable(_ shown: TiersShown) -> TierGame? {
    guard let game = shown.home.current, game.startedBy == .me, game.state == .ranking else {
      return nil
    }
    switch shown.screen {
    case .overview, .waiting, .ranking: return game
    case .themes, .guessing, .sideBySide: return nil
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
    case .themes, .ranking, .guessing, .waiting: false
    }
  }

  private static func back(from screen: TiersScreen) -> TiersScreen? {
    switch screen {
    case .overview: nil
    case .guessing(let game, let board, _): .ranking(game, board)
    case .themes, .ranking, .waiting, .sideBySide: .overview
    }
  }

  private static func apply(_ move: BoardMove, to board: inout TierBoard) {
    switch move {
    case .place(let card, let row): board.place(card, in: row)
    case .pick(let card): board.pick(card)
    case .tapRow(let row): board.tapRow(row)
    case .tapUnplaced: board.tapUnplaced()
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
