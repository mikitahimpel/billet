import Foundation

/// The words of tier lists (docs/tier-lists.md#screens-and-copy). `partner` is the partner's name
/// on this phone, else ``fallbackPartner``. A result names cards and rows, never a person.
public enum TiersCopy {
  public static let title = "Tier lists"
  public static let fallbackPartner = "your partner"

  /// What the Us card says and what its button does.
  public enum CardAction: Equatable, Sendable {
    case invite
    case open
  }

  public struct CardText: Equatable, Sendable {
    public let line: String
    public let button: String
    public let action: CardAction
  }

  public static func card(_ home: TiersHome, partner: String) -> CardText {
    guard home.paired else {
      return CardText(
        line: "Rank things together. Invite your partner to play.", button: "Invite",
        action: .invite)
    }
    if let game = home.current {
      return current(game, partner: partner)
    }
    if let last = home.past.first, home.newGame != .free {
      let line =
        home.newGame == .locked
        ? "Your free game is kept here. New games come with Ourio Plus."
        : "\(last.title): \(sameRow(last.sameRow, of: last.cards))."
      return CardText(line: line, button: "Open", action: .open)
    }
    switch home.newGame {
    case .free:
      return CardText(
        line: "Rank twelve things on your own, then see both lists side by side.",
        button: "Start", action: .open)
    case .plus, .busy, .unpaired:
      return CardText(
        line: "Pick a theme and rank it, each on your own.", button: "New game", action: .open)
    case .locked:
      return CardText(
        line: "New games come with Ourio Plus.", button: "See Ourio Plus", action: .open)
    }
  }

  private static func current(_ game: TierGame, partner: String) -> CardText {
    let title = game.theme.title
    guard game.mine == nil else {
      return CardText(
        line: "Waiting for \(possessive(partner)) list.", button: "See my list", action: .open)
    }
    switch game.startedBy {
    case .partner:
      return CardText(
        line: "\(partner) started \(title). Your turn.", button: "Rank", action: .open)
    case .me:
      return CardText(
        line: "You started \(title). Your turn to rank.", button: "Rank", action: .open)
    }
  }

  /// "same row for 5 of 12"; the header capitalises it.
  public static func sameRow(_ same: Int, of cards: Int) -> String {
    "same row for \(same) of \(cards)"
  }

  public static func sameRowHeader(_ same: Int, of cards: Int) -> String {
    "Same row for \(same) of \(cards)"
  }

  // MARK: pick a theme

  public static let pickTitle = "Pick a theme"
  public static let freeHeader = "Your free game"
  public static let freeLine = "One whole game is free for the two of you."

  public static func cardCount(_ count: Int) -> String {
    count == 1 ? "1 card" : "\(count) cards"
  }

  // MARK: rank

  public static func placed(_ placed: Int, of total: Int) -> String {
    "\(placed) of \(total)"
  }

  public static let stillToPlace = "Still to place"
  public static let placeEvery = "Place every card to finish."
  public static let putHere = "Put here"
  public static let notPlaced = "Not placed"

  public static func cardLabel(_ card: TierCard, row: TierRow?) -> String {
    guard let row else { return "\(card.word), not placed" }
    return "\(card.word), in row \(row.letter)"
  }

  public static func moveTo(_ row: TierRow) -> String { "Move to \(row.letter)" }

  public static func rowLabel(_ row: TierRow, cards: [TierCard]) -> String {
    let count = cards.count == 1 ? "1 card" : "\(cards.count) cards"
    guard !cards.isEmpty else { return "Row \(row.letter), no cards" }
    return "Row \(row.letter), \(count): \(cards.map(\.word).joined(separator: ", "))"
  }

  // MARK: guess

  public static func guessTitle(partner: String) -> String {
    "Guess \(possessive(partner)) list"
  }

  public static func guessLine(partner: String) -> String {
    "Where did \(partner) put these three?"
  }

  public static let skipGuessing = "Skip guessing"

  // MARK: waiting

  public static let waitingTitle = "Your list is in"

  public static func waitingLine(partner: String) -> String {
    "When \(partner) finishes, you'll see both side by side."
  }

  public static let changeList = "Change my list"
  public static let dropGame = "Drop this game"

  // MARK: side by side

  public static let you = "You"
  public static let sameRowTitle = "Same row"
  public static let furthestTitle = "Furthest apart"
  public static let nothingFar = "Nothing more than one row apart."
  public static let noGuesses = "No guesses this time."

  public static func myGuesses(_ results: [GuessResult]) -> String {
    "Your guesses: \(rightCount(results))"
  }

  public static func partnerGuesses(_ results: [GuessResult], partner: String) -> String {
    "\(possessive(partner).capitalizedFirst) guesses: \(rightCount(results))"
  }

  /// "Salad: you said B, Mia put it in D."
  public static func myGuess(_ result: GuessResult, word: String, partner: String) -> String {
    "\(word): you said \(result.guessed.letter), \(partner) put it in \(result.actual.letter)."
  }

  public static func partnerGuess(_ result: GuessResult, word: String, partner: String) -> String {
    "\(word): \(partner) said \(result.guessed.letter), you put it in \(result.actual.letter)."
  }

  public static func apart(_ mine: TierRow, _ theirs: TierRow) -> String {
    "\(mine.letter) / \(theirs.letter)"
  }

  // MARK: overview and past games

  public static let newGame = "New game"
  public static let pastGames = "Past games"
  public static let plusLine = "New games come with Ourio Plus."
  public static let seePlus = "See Ourio Plus"

  /// "Dinners · 12 March · same row for 5 of 12"
  public static func past(_ game: TierGameSummary) -> String {
    let day = Date(timeIntervalSince1970: TimeInterval(game.openedAt) / 1000)
    let date = day.formatted(.dateTime.day().month(.wide))
    return "\(game.title) · \(date) · \(sameRow(game.sameRow, of: game.cards))"
  }

  // MARK: failures

  public static func failure(_ failure: TiersFailure) -> String {
    switch failure {
    case .stale: "This game changed meanwhile. Here it is now."
    case .needsPlus: "New games come with Ourio Plus."
    case .unavailable: "Couldn't reach Ourio. Try again."
    }
  }

  private static func rightCount(_ results: [GuessResult]) -> String {
    "\(results.filter(\.right).count) of \(results.count) right"
  }

  /// "Mia's", "your partner's".
  private static func possessive(_ name: String) -> String {
    name.hasSuffix("s") ? "\(name)'" : "\(name)'s"
  }
}

extension String {
  fileprivate var capitalizedFirst: String {
    prefix(1).uppercased() + dropFirst()
  }
}
