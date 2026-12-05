import Foundation

/// Why an own theme can't be saved yet, in the order the editor names them.
public enum DraftProblem: Equatable, Sendable {
  case noName
  case nameTooLong
  case tooFewCards
  case tooManyCards
  case wordTooLong
}

/// An own theme being made or changed (docs/tier-lists.md#make-your-own-plus). It never starts
/// blank: from a ready theme's cards, from an own theme, or from a name and the library's ticks.
public struct ThemeDraft: Equatable, Sendable {
  /// The own theme being changed; nil for a new one.
  public let id: String?
  public let from: ThemeMadeFrom
  public var title: String
  public var emoji: String
  public private(set) var cards: [TierCard]
  /// Counts the cards added by hand, so each gets an id no other card has.
  private var added: Int

  public init(
    id: String? = nil, from: ThemeMadeFrom, title: String, emoji: String, cards: [TierCard]
  ) {
    self.id = id
    self.from = from
    self.title = title
    self.emoji = emoji
    self.cards = cards
    self.added = 0
  }

  /// "Make it yours": a ready theme's cards and name.
  public static func template(_ theme: LibraryTemplate) -> ThemeDraft {
    ThemeDraft(from: .template, title: theme.title, emoji: theme.emoji, cards: theme.cards)
  }

  /// A change to one of the pair's themes.
  public static func editing(_ theme: OwnTheme) -> ThemeDraft {
    ThemeDraft(
      id: theme.id, from: .template, title: theme.title, emoji: theme.emoji, cards: theme.cards)
  }

  /// "From the card library": a name to come, and nothing ticked yet.
  public static let library = ThemeDraft(from: .library, title: "", emoji: "✨", cards: [])

  public var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

  public func contains(_ card: String) -> Bool { cards.contains { $0.id == card } }

  /// Ticks a library card, or unticks it.
  public mutating func toggle(_ card: TierCard) {
    if contains(card.id) {
      remove(card.id)
      return
    }
    cards.append(card)
  }

  public mutating func remove(_ card: String) {
    cards.removeAll { $0.id == card }
  }

  public mutating func rename(_ card: String, to word: String) {
    replace(card) { TierCard(id: $0.id, word: word, picture: $0.picture) }
  }

  public mutating func setPicture(_ picture: CardPicture?, of card: String) {
    replace(card) { TierCard(id: $0.id, word: $0.word, picture: picture) }
  }

  /// "Add your own card": an emoji-less word with an id of its own.
  public mutating func addCard(_ word: String) {
    let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var id: String
    repeat {
      added += 1
      id = "own-card-\(added)"
    } while contains(id)
    cards.append(TierCard(id: id, word: trimmed))
  }

  /// The first thing stopping a save, or nil when it can go.
  public var problem: DraftProblem? {
    if trimmedTitle.isEmpty { return .noName }
    if trimmedTitle.count > maxThemeTitleLength { return .nameTooLong }
    if cards.count < minOwnThemeCards { return .tooFewCards }
    if cards.count > maxOwnThemeCards { return .tooManyCards }
    let wordTooLong = cards.contains { card in
      let word = card.word.trimmingCharacters(in: .whitespacesAndNewlines)
      return word.isEmpty || word.count > maxCardWordLength
    }
    if wordTooLong { return .wordTooLong }
    return nil
  }

  public var request: SaveOwnThemeRequest {
    let trimmed = cards.map { card in
      TierCard(
        id: card.id, word: card.word.trimmingCharacters(in: .whitespacesAndNewlines),
        picture: card.picture)
    }
    return SaveOwnThemeRequest(
      id: id, title: trimmedTitle, emoji: emoji, cards: trimmed, from: from)
  }

  private mutating func replace(_ card: String, with change: (TierCard) -> TierCard) {
    guard let index = cards.firstIndex(where: { $0.id == card }) else { return }
    cards[index] = change(cards[index])
  }
}

/// Where "make one together" starts: each card in the row between both lists, rounded towards the
/// higher row. Mirrors `middleRanking` in `packages/contracts/tiers/src/tier-rules.ts`.
public func middleRanking(_ mine: Ranking, _ partner: Ranking) -> Ranking {
  let rows = TierRow.allCases
  var middle: Ranking = [:]
  for (card, row) in mine {
    guard let theirs = partner[card] else { continue }
    let a = rows.firstIndex(of: row)!
    let b = rows.firstIndex(of: theirs)!
    middle[card] = rows[(a + b) / 2]
  }
  return middle
}
