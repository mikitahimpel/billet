import PuzzlesInterface

/// A game of checkers replayed from its round's moves, the same on both phones.
///
/// - `start [first]` opens the game: `first` 0 gives the starter dark, so they move first; 1 gives
///   dark to the partner.
/// - `place [from, to]` is one step of a piece (`CheckersStep`). A step that is not legal now, or
///   that its member may not make, changes nothing: both phones skip it alike.
///
/// With `checksMover` the starter plays only their side and anyone else only the other. A phone
/// passed between two people on a sofa has one member for both sides and does not check.
public struct CheckersGame: Equatable, Sendable {
  public enum First: Int, Sendable {
    case starter = 0
    case partner = 1
  }

  public let round: String
  public let checksMover: Bool
  public private(set) var starter: String?
  public private(set) var first: First = .starter
  /// Set from outside only by tests, to start from a position.
  public internal(set) var board = CheckersBoard.opening

  public init(round: String, moves: [PuzzleMove] = [], checksMover: Bool) {
    self.round = round
    self.checksMover = checksMover
    for move in moves { apply(move) }
  }

  /// Whether `member` plays `side`. Before the start is known no one does.
  public func plays(_ member: String, _ side: CheckersSide) -> Bool {
    guard let starter else { return false }
    if !checksMover { return true }
    return side == self.side(of: member, starter: starter)
  }

  /// The side `member` plays when sides are checked.
  public func side(of member: String) -> CheckersSide? {
    starter.map { side(of: member, starter: $0) }
  }

  private func side(of member: String, starter: String) -> CheckersSide {
    let startersSide: CheckersSide = first == .starter ? .dark : .light
    return member == starter ? startersSide : startersSide.other
  }

  /// Applies one move; true when it hands the turn to the other member, which is when the room
  /// tells them it is their move.
  @discardableResult
  public mutating func apply(_ move: PuzzleMove) -> Bool {
    switch move.kind {
    case .start:
      starter = move.by
      first = move.arg(0).flatMap(First.init(rawValue:)) ?? .starter
      board = .opening
      return checksMover && first == .partner
    case .place:
      guard let from = move.arg(0), let to = move.arg(1),
        plays(move.by, board.turn), board.squares.indices.contains(from)
      else { return false }
      let before = board.turn
      guard board.play(CheckersStep(from: from, to: to)) else { return false }
      return checksMover && (board.turn != before || board.outcome != nil)
    case .set, .clear, .mark, .unmark, .lift:
      return false
    }
  }

  /// Whether the move with this member and id hands the turn over, replaying `moves` up to it.
  public static func handsOver(
    _ move: PuzzleMove, in moves: [PuzzleMove], round: String, checksMover: Bool
  ) -> Bool {
    var game = CheckersGame(round: round, checksMover: checksMover)
    for each in moves {
      let passed = game.apply(each)
      if each.id == move.id, each.by == move.by { return passed }
    }
    return false
  }

  // MARK: Round ids

  /// `c-` and sixteen hex digits from the seed. The board needs no seed; it only makes each
  /// game's id new, so a start replaces the game before it.
  public static func roundID(seed: UInt64) -> String {
    let hex = String(seed, radix: 16)
    return "c-\(String(repeating: "0", count: 16 - hex.count))\(hex)"
  }

  public static func isRoundID(_ id: String) -> Bool {
    let parts = id.split(separator: "-", omittingEmptySubsequences: false)
    return parts.count == 2 && parts[0] == "c" && parts[1].count == 16
      && UInt64(parts[1], radix: 16) != nil
  }
}
