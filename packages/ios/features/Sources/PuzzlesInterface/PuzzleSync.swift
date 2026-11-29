/// One phone's side of a round: the log, and the moves on their way to the room. Moves go one at a
/// time in the order they were made, so two quick changes to one cell arrive as they were meant; a
/// move that cannot be sent waits here until the room answers again.
public struct PuzzleSync: Equatable, Sendable {
  public let me: String
  /// Fresh each time a game screen opens, so this phone's move ids never repeat an earlier
  /// sitting's.
  public let salt: String
  public private(set) var log: PuzzleLog
  /// A send failed and moves are waiting on this phone.
  public private(set) var unsent = false
  /// The id of the move on its way, if one is.
  private var sending: String?
  /// Moves made in this sitting, for their ids.
  private var made = 0

  public init(log: PuzzleLog, me: String, salt: String) {
    self.log = log
    self.me = me
    self.salt = salt
  }

  public var round: String { log.round }

  /// A new move of this phone's, and the move to send now if none is on its way.
  public mutating func make(_ kind: PuzzleMove.Kind, _ args: [Int] = []) -> (
    PuzzleMove, PuzzleMove?
  ) {
    made += 1
    let move = PuzzleMove(
      id: "\(salt)-\(log.round.suffix(8))-\(made)", by: me, kind: kind, args: args)
    log.add(move)
    return (move, sending == nil ? next() : nil)
  }

  /// The room's round after a send or a fetch, and the next move to send.
  public mutating func kept(_ room: PuzzleRound) -> (PuzzleLog.Adoption, PuzzleMove?) {
    let adoption = log.adopt(room)
    if let sending, !log.pending.contains(where: { $0.id == sending }) { self.sending = nil }
    if log.pending.isEmpty { unsent = false }
    return (adoption, sending == nil ? next() : nil)
  }

  public mutating func failed() {
    sending = nil
    unsent = true
  }

  /// The socket is back: the oldest waiting move, if nothing is on its way.
  public mutating func online() -> PuzzleMove? {
    sending == nil ? next() : nil
  }

  /// A relayed move; false when one before it was missed and the round should be fetched.
  public mutating func received(_ move: PuzzleMove) -> Bool {
    log.received(move)
  }

  private mutating func next() -> PuzzleMove? {
    guard let first = log.pending.first else { return nil }
    sending = first.id
    return first
  }
}
