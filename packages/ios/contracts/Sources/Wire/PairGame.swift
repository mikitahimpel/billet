/// Which puzzle. `PairGamesResponse` leaves out rounds of a kind this build does not know.
public enum PairGameKind: String, Codable, Hashable, Sendable, CaseIterable {
  case sudoku, shelf, keys, checkers, kitchen
}

/// Lowercase letters, digits and hyphens, a letter or digit first, at most 40 characters.
enum PairGameIdShape {
  static func isValid(_ text: String) -> Bool {
    let bytes = text.utf8
    guard bytes.count <= 40, let first = bytes.first, isLetterOrDigit(first) else { return false }
    return bytes.allSatisfy { isLetterOrDigit($0) || $0 == UInt8(ascii: "-") }
  }

  private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
    (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
      || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
  }

  static func decode(_ decoder: any Decoder, as name: String) throws -> String {
    let value = try decoder.singleValueContainer().decode(String.self)
    guard isValid(value) else {
      throw DecodingError.dataCorrupted(
        .init(
          codingPath: decoder.codingPath,
          debugDescription: "\(name): lowercase letters, digits and hyphens, at most 40"
        ))
    }
    return value
  }
}

/// Made by the phone from the puzzle's seed and level, e.g. `s-e-3f2a9c01d4b7e6a0`. The server
/// stores no board, so the round id is all a partner needs to make the same puzzle.
public struct PairGameRoundId: Codable, Hashable, Sendable {
  public let rawValue: String

  public init?(rawValue: String) {
    guard PairGameIdShape.isValid(rawValue) else { return nil }
    self.rawValue = rawValue
  }

  public init(from decoder: any Decoder) throws {
    rawValue = try PairGameIdShape.decode(decoder, as: "PairGameRoundId")
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Made once by the phone for each move and sent again on every retry, so a retry is kept once.
public struct PairGameMoveId: Codable, Hashable, Sendable {
  public let rawValue: String

  public init?(rawValue: String) {
    guard PairGameIdShape.isValid(rawValue) else { return nil }
    self.rawValue = rawValue
  }

  public init(from decoder: any Decoder) throws {
    rawValue = try PairGameIdShape.decode(decoder, as: "PairGameMoveId")
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// `start` opens a new round, which becomes the game's current one. `set`/`clear`: a digit in a
/// cell. `mark`/`unmark`: a pencil mark. `place`/`lift`: a piece on the shelf.
public enum PairGameMoveKind: String, Codable, Hashable, Sendable {
  case start, set, clear, mark, unmark, place, lift
}

/// `n` is the move's place in its round, from 1, given by the room. `args` are up to 4 integers
/// from -1 to 9999 whose meaning is the game's: `set` is `[cell, digit]`, `place` is
/// `[piece, x, y, turns]`. `at` is epoch milliseconds.
public struct PairGameMove: Codable, Hashable, Sendable {
  public let id: PairGameMoveId
  public let n: Int
  public let by: UserId
  public let kind: PairGameMoveKind
  public let args: [Int]
  public let at: Int

  public init(id: PairGameMoveId, n: Int, by: UserId, kind: PairGameMoveKind, args: [Int], at: Int)
  {
    self.id = id
    self.n = n
    self.by = by
    self.kind = kind
    self.args = args
    self.at = at
  }
}

/// A round and every move in it, oldest first.
public struct PairGameRound: Codable, Hashable, Sendable {
  public let game: PairGameKind
  public let round: PairGameRoundId
  public let moves: [PairGameMove]

  public init(game: PairGameKind, round: PairGameRoundId, moves: [PairGameMove]) {
    self.game = game
    self.round = round
    self.moves = moves
  }
}

/// The current round of each game that has one: none, one or both kinds.
public struct PairGamesResponse: Codable, Hashable, Sendable {
  public let rounds: [PairGameRound]

  public init(rounds: [PairGameRound]) {
    self.rounds = rounds
  }

  private enum CodingKeys: String, CodingKey {
    case rounds
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    rounds = try container.decodeLossyArray(PairGameRound.self, forKey: .rounds)
  }
}

/// Answered with the game's current round after it. The same `id` again changes nothing. A move
/// for a round that is not current is not stored: the answer shows the round the room holds, or
/// `round` with no moves when the game has none, and the phone adopts it.
public struct PairGameMoveRequest: Codable, Hashable, Sendable {
  public let game: PairGameKind
  public let round: PairGameRoundId
  public let id: PairGameMoveId
  public let kind: PairGameMoveKind
  public let args: [Int]
  /// The move ends this phone's turn, so the room tells the partner it is their move. Left out
  /// rather than false, so a game without turns sends what it always sent.
  public let handsOver: Bool?

  public init(
    game: PairGameKind, round: PairGameRoundId, id: PairGameMoveId, kind: PairGameMoveKind,
    args: [Int], handsOver: Bool? = nil
  ) {
    self.game = game
    self.round = round
    self.id = id
    self.kind = kind
    self.args = args
    self.handsOver = handsOver
  }
}
