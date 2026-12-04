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
public enum CardPicture: Equatable, Sendable, Decodable {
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
}

public struct TierCard: Equatable, Identifiable, Sendable, Decodable {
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
  /// Its one free game, starter themes only.
  case free
  case plus
  /// The free game is used and the pair has no Plus.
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
}

/// `GET /v1/tiers`. `past` is every finished game, newest first.
public struct TiersHome: Equatable, Sendable, Decodable {
  public let packs: [PackEntry]
  public let current: TierGame?
  public let past: [TierGameSummary]
  public let paired: Bool
  public let plus: TiersPlus
  public let newGame: NewGame

  /// Whether this pair may start a game on the theme now.
  public func canStart(_ slug: String) -> Bool {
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
