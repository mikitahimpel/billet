import Foundation

/// The games two play on one board, each from its own phone or together on one.
public enum PuzzleGame: String, CaseIterable, Codable, Sendable {
  case sudoku
  case shelf
  case keys
  case checkers
  /// The kitchen's table of dishes (docs/kitchen-cooking.md); not a board, the same log.
  case kitchen
}

/// One small change to a round. The room numbers the moves it keeps (`n`, from 1); a move made on
/// this phone and not yet kept has `n` 0. `by` is the member who made it, `args` mean what the game
/// says they mean.
public struct PuzzleMove: Equatable, Codable, Sendable {
  public enum Kind: String, CaseIterable, Codable, Sendable {
    case start, set, clear, mark, unmark, place, lift
  }

  public let id: String
  public let n: Int
  public let by: String
  public let kind: Kind
  public let args: [Int]

  public init(id: String, n: Int = 0, by: String, kind: Kind, args: [Int] = []) {
    self.id = id
    self.n = n
    self.by = by
    self.kind = kind
    self.args = args
  }

  public func arg(_ index: Int) -> Int? { args.indices.contains(index) ? args[index] : nil }
}

/// A round as the room keeps it: its id, made from the puzzle's seed, and every kept move in order.
public struct PuzzleRound: Equatable, Codable, Sendable {
  public let game: PuzzleGame
  public let id: String
  public let moves: [PuzzleMove]

  public init(game: PuzzleGame, id: String, moves: [PuzzleMove]) {
    self.game = game
    self.id = id
    self.moves = moves
  }

  /// Who opened the round: the `start` move's member.
  public var starter: String? { moves.first { $0.kind == .start }?.by }
}

/// A round as this phone holds it: what the room kept, then this phone's moves on their way to it.
/// Replaying `moves` in order gives the board both phones agree on once the pending ones arrive.
public struct PuzzleLog: Equatable, Sendable {
  public let game: PuzzleGame
  public private(set) var round: String
  public private(set) var kept: [PuzzleMove]
  public private(set) var pending: [PuzzleMove]

  public init(game: PuzzleGame, round: String, kept: [PuzzleMove] = [], pending: [PuzzleMove] = [])
  {
    self.game = game
    self.round = round
    self.kept = kept
    self.pending = pending
  }

  public init(_ round: PuzzleRound) {
    self.init(game: round.game, round: round.id, kept: round.moves)
  }

  public var moves: [PuzzleMove] { kept + pending }

  public var starter: String? { moves.first { $0.kind == .start }?.by }

  /// The last number the room gave; a move numbered past the next one means one was missed.
  public var lastKept: Int { kept.last?.n ?? 0 }

  public mutating func add(_ move: PuzzleMove) {
    pending.append(move)
  }

  /// What a room answer does to this log.
  public enum Adoption: Equatable, Sendable {
    /// Same round: kept moves replaced, the pending ones the room has dropped.
    case updated
    /// The room is on another round; this phone's pending moves for the old one are dropped.
    case replaced
  }

  /// Takes the room's view of the game.
  @discardableResult
  public mutating func adopt(_ room: PuzzleRound) -> Adoption {
    guard room.id == round else {
      self = PuzzleLog(room)
      return .replaced
    }
    kept = room.moves
    let stored = Set(room.moves.map { Key($0) })
    pending.removeAll { stored.contains(Key($0)) }
    return .updated
  }

  /// One move the room relayed for this round. False when it skips a number this phone has not
  /// seen: the log is left as it was and the round should be fetched.
  public mutating func received(_ move: PuzzleMove) -> Bool {
    if kept.contains(where: { $0.n == move.n }) { return true }
    guard move.n == lastKept + 1 else { return false }
    kept.append(move)
    pending.removeAll { Key($0) == Key(move) }
    return true
  }

  /// Ids are unique per member, so the pair (member, id) names one move.
  private struct Key: Hashable {
    let by: String
    let id: String

    init(_ move: PuzzleMove) {
      by = move.by
      id = move.id
    }
  }
}

/// Where the partner's finger is on the same round, sent live while both have the game open.
public enum PuzzleCursor: Equatable, Sendable {
  /// Not in this game.
  case away
  /// In the game with nothing picked.
  case here
  /// On a cell or holding a piece: what `at` means is the game's.
  case at(Int)

  /// The number on the wire: -1 for away, 999 for here.
  public var wire: Int {
    switch self {
    case .away: -1
    case .here: 999
    case .at(let index): index
    }
  }

  public init(wire: Int) {
    switch wire {
    case ..<0: self = .away
    case 999...: self = .here
    default: self = .at(wire)
    }
  }
}
