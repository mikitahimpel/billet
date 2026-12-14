import Foundation

// Mirrors `packages/contracts/tiers/src/tier-card.ts` and `tiers-api.ts`. The server computes every
// result (the guess cards, the same rows, the cards furthest apart), so no rule is mirrored here.

/// The five rows, top first. Shown as letters, never as "best" or "worst".
public enum TierRow: String, Codable, CaseIterable, Comparable, Sendable {
  case s, a, b, c, d

  public var letter: String { rawValue.uppercased() }

  public static func < (lhs: TierRow, rhs: TierRow) -> Bool {
    allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
  }
}

/// Where an image comes from: our own artwork, a photo the pair took (Plus), or a picture whose
/// licence asks for a credit.
public enum ImageSource: String, Codable, Sendable {
  case ourio, pair, licensed
}

/// A card's picture. An app that does not know a kind shows the card's word alone.
public enum CardPicture: Equatable, Sendable, Codable {
  case emoji(String)
  case image(image: String, source: ImageSource, attribution: String?)

  private enum CodingKeys: String, CodingKey {
    case kind, emoji, image, source, attribution
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    switch try container.decode(String.self, forKey: .kind) {
    case "emoji":
      self = .emoji(try container.decode(String.self, forKey: .emoji))
    case "image":
      self = .image(
        image: try container.decode(String.self, forKey: .image),
        source: try container.decode(ImageSource.self, forKey: .source),
        attribution: try container.decodeIfPresent(String.self, forKey: .attribution))
    case let other:
      throw DecodingError.dataCorruptedError(
        forKey: .kind, in: container, debugDescription: "unknown picture \(other)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .emoji(let emoji):
      try container.encode("emoji", forKey: .kind)
      try container.encode(emoji, forKey: .emoji)
    case .image(let image, let source, let attribution):
      try container.encode("image", forKey: .kind)
      try container.encode(image, forKey: .image)
      try container.encode(source, forKey: .source)
      try container.encode(attribution, forKey: .attribution)
    }
  }

  /// A photo the pair uploaded, by its media key.
  public static func photo(_ key: String) -> CardPicture {
    .image(image: key, source: .pair, attribution: nil)
  }

  /// The media key of the pair's photo, if the picture is one.
  public var photoKey: String? {
    if case .image(let key, .pair, _) = self { return key }
    return nil
  }
}

public struct TierCard: Equatable, Identifiable, Sendable, Codable {
  public let id: String
  public let word: String
  public let picture: CardPicture?

  public init(id: String, word: String, picture: CardPicture? = nil) {
    self.id = id
    self.word = word
    self.picture = picture
  }

  private enum CodingKeys: String, CodingKey {
    case id, word, picture
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    word = try container.decode(String.self, forKey: .word)
    // A picture of a kind this build doesn't know leaves the word alone.
    picture = (try? container.decodeIfPresent(CardPicture.self, forKey: .picture)) ?? nil
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(word, forKey: .word)
    try container.encodeIfPresent(picture, forKey: .picture)
  }

  /// The emoji to draw in front of the word, if the picture is one.
  public var emoji: String? {
    if case .emoji(let emoji) = picture { return emoji }
    return nil
  }
}

/// Every card of a game once, by its id.
public typealias Ranking = [String: TierRow]

public let guessesPerGame = 3

public struct TierGuess: Equatable, Sendable, Codable {
  public let card: String
  public let row: TierRow

  public init(card: String, row: TierRow) {
    self.card = card
    self.row = row
  }
}

public enum TiersPlus: String, Decodable, Sendable {
  case active, offered, closed
}

/// Whether the pair may start a game now.
public enum NewGame: String, Decodable, Sendable {
  /// A free game on the starter themes: the pair's one free game, or any game while Plus is
  /// `closed` to the caller.
  case free
  case plus
  /// The free game is used and Plus is offered but not bought.
  case locked
  case unpaired
  /// A game is open: finish or drop it first.
  case busy
}

public enum Side: String, Decodable, Sendable {
  case me, partner
}

public enum TierGameState: String, Decodable, Sendable {
  case ranking, open
}

public enum TierProgress: String, Decodable, Sendable {
  case none, ranked
}

public enum PackAccess: String, Decodable, Sendable {
  case starter, plus
}

public struct GameTheme: Equatable, Sendable, Decodable {
  public let ref: String
  public let title: String
  public let emoji: String
  public let cards: [TierCard]
}

public struct MyList: Equatable, Sendable, Decodable {
  public let ranking: Ranking
  public let guesses: [TierGuess]
}

public struct GuessResult: Equatable, Sendable, Decodable {
  public let card: String
  public let guessed: TierRow
  public let actual: TierRow
  public let right: Bool
}

public struct TierResult: Equatable, Sendable, Decodable {
  public let partner: Ranking
  public let sameRow: [String]
  public let furthest: [String]
  /// Empty when that side skipped guessing.
  public let myGuesses: [GuessResult]
  public let partnerGuesses: [GuessResult]
}

/// The one list both make together, once the game is open (Plus).
public struct TogetherList: Equatable, Sendable, Decodable {
  public let ranking: Ranking
  /// Raised by every save; a save from an older version is refused.
  public let version: Int
  public let movedBy: Side
  public let movedAt: Int
}

public struct TierGame: Equatable, Identifiable, Sendable, Decodable {
  public let id: String
  public let theme: GameTheme
  public let startedBy: Side
  public let startedAt: Int
  public let openedAt: Int?
  public let state: TierGameState
  public let free: Bool
  public let guessCards: [String]
  public let mine: MyList?
  public let partner: TierProgress
  public let result: TierResult?
  /// Nil until one is made, and from a server before release 2.
  public let together: TogetherList?

  public func card(_ id: String) -> TierCard? {
    theme.cards.first { $0.id == id }
  }
}

public struct TierGameSummary: Equatable, Identifiable, Sendable, Decodable {
  public let id: String
  public let title: String
  public let emoji: String
  public let openedAt: Int
  public let sameRow: Int
  public let cards: Int
}

public struct ThemeEntry: Equatable, Identifiable, Sendable, Decodable {
  public let slug: String
  public let title: String
  public let emoji: String
  public let cards: Int

  public var id: String { slug }
}

public struct PackEntry: Equatable, Identifiable, Sendable, Decodable {
  public let id: String
  public let title: String
  public let access: PackAccess
  public let themes: [ThemeEntry]

  func with(themes: [ThemeEntry]) -> PackEntry {
    PackEntry(id: id, title: title, access: access, themes: themes)
  }
}

/// A theme the pair made; either partner may change or delete it.
public struct OwnTheme: Equatable, Identifiable, Sendable, Decodable {
  public let id: String
  public let title: String
  public let emoji: String
  public let cards: [TierCard]
  public let madeBy: Side
  public let madeAt: Int
  public let version: Int
}

/// `GET /v1/tiers`. `past` is every finished game, newest first.
public struct TiersHome: Equatable, Sendable, Decodable {
  public let packs: [PackEntry]
  /// Absent from a server before release 2.
  public let own: [OwnTheme]?
  public let current: TierGame?
  public let past: [TierGameSummary]
  public let paired: Bool
  public let plus: TiersPlus
  public let newGame: NewGame

  public var ownThemes: [OwnTheme] { own ?? [] }

  /// Whether anything about Plus may be shown: a chip, a line, a way to buy it.
  public var offersPlus: Bool { plus != .closed }

  /// The ready themes to show. Where Plus can't be bought, a theme only Plus opens isn't shown.
  public var shownThemes: [ThemeEntry] {
    packs.flatMap(\.themes).filter { offersPlus || canStart($0.slug) }
  }

  /// The packs to show, each with the themes it may show; a pack left with none goes.
  public var shownPacks: [PackEntry] {
    packs.compactMap { pack in
      let themes = pack.themes.filter { offersPlus || canStart($0.slug) }
      return themes.isEmpty ? nil : pack.with(themes: themes)
    }
  }

  /// The pair's own themes to show: they start only under Plus, so none while it's closed.
  public var shownOwnThemes: [OwnTheme] { offersPlus ? ownThemes : [] }

  /// Whether this pair may start a game on the theme (a slug or an own theme's id) now.
  public func canStart(_ slug: String) -> Bool {
    if ownThemes.contains(where: { $0.id == slug }) { return newGame == .plus }
    guard let pack = packs.first(where: { $0.themes.contains { $0.slug == slug } }) else {
      return false
    }
    switch newGame {
    case .plus: return true
    case .free: return pack.access == .starter
    case .locked, .unpaired, .busy: return false
    }
  }
}

public struct StartTierGameRequest: Equatable, Sendable, Encodable {
  public let theme: String

  public init(theme: String) {
    self.theme = theme
  }
}

public struct SaveTierListRequest: Equatable, Sendable, Encodable {
  public let game: String
  public let ranking: Ranking
  public let guesses: [TierGuess]
}

public struct TierGameRequest: Equatable, Sendable, Encodable {
  public let game: String

  public init(game: String) {
    self.game = game
  }
}

/// A shelf of the card library.
public struct LibraryCategory: Equatable, Identifiable, Sendable, Decodable {
  public let id: String
  public let title: String
  /// Lowercase words a theme's name may share with the shelf, for "Suggested".
  public let keywords: [String]
  public let cards: [TierCard]
}

/// A ready theme with its cards, for "Make it yours".
public struct LibraryTemplate: Equatable, Identifiable, Sendable, Decodable {
  public let slug: String
  public let title: String
  public let emoji: String
  public let cards: [TierCard]

  public var id: String { slug }
}

/// `GET /v1/tiers/library`.
public struct TierLibrary: Equatable, Sendable, Decodable {
  public let categories: [LibraryCategory]
  public let templates: [LibraryTemplate]

  public init(categories: [LibraryCategory], templates: [LibraryTemplate]) {
    self.categories = categories
    self.templates = templates
  }

  /// The shelves sharing a word with the theme's name, the best match first.
  public func suggested(for name: String) -> [LibraryCategory] {
    let words = name.lowercased().split { !$0.isLetter }.map(String.init)
    let scored = categories.map { category in
      (category, words.filter { category.keywords.contains($0) }.count)
    }
    return scored.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.map(\.0)
  }
}

/// How an own theme was begun.
public enum ThemeMadeFrom: String, Encodable, Sendable {
  case template, library
}

public let minOwnThemeCards = 4
public let maxOwnThemeCards = 20
public let maxCardWordLength = 24
public let maxThemeTitleLength = 24

public struct SaveOwnThemeRequest: Equatable, Sendable, Encodable {
  /// Nil for a new theme.
  public let id: String?
  public let title: String
  public let emoji: String
  public let cards: [TierCard]
  public let from: ThemeMadeFrom

  public init(id: String?, title: String, emoji: String, cards: [TierCard], from: ThemeMadeFrom) {
    self.id = id
    self.title = title
    self.emoji = emoji
    self.cards = cards
    self.from = from
  }

  private enum CodingKeys: String, CodingKey {
    case id, title, emoji, cards, from
  }

  /// `id` goes as null for a new theme: the server's schema asks for the key.
  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(title, forKey: .title)
    try container.encode(emoji, forKey: .emoji)
    try container.encode(cards, forKey: .cards)
    try container.encode(from, forKey: .from)
  }
}

public struct DeleteOwnThemeRequest: Equatable, Sendable, Encodable {
  public let theme: String

  public init(theme: String) {
    self.theme = theme
  }
}

public struct SaveTogetherRequest: Equatable, Sendable, Encodable {
  public let game: String
  public let ranking: Ranking
  /// The version this phone last read; 0 for the first save.
  public let version: Int

  public init(game: String, ranking: Ranking, version: Int) {
    self.game = game
    self.ranking = ranking
    self.version = version
  }
}
