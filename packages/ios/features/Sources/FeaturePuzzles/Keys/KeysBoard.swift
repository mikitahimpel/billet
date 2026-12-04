import PuzzlesInterface

/// The lock's dials after every move of a round, in order. `set [dial, symbol]` turns a dial to a
/// symbol; `clear [dial]` turns it back to blank. A move that names no dial of this lock, or a
/// symbol it does not have, changes nothing: both phones skip it alike.
public struct KeysBoard: Equatable, Sendable {
  public let lock: KeysLock
  public private(set) var dials: [Int?]

  public init(lock: KeysLock, moves: [PuzzleMove] = []) {
    self.lock = lock
    dials = Array(repeating: nil, count: lock.level.dials)
    for move in moves { apply(move) }
  }

  public mutating func apply(_ move: PuzzleMove) {
    guard let dial = move.arg(0), dials.indices.contains(dial) else { return }
    switch move.kind {
    case .set:
      guard let symbol = move.arg(1), (0..<lock.level.symbols).contains(symbol) else { return }
      dials[dial] = symbol
    case .clear:
      dials[dial] = nil
    case .start, .mark, .unmark, .place, .lift:
      return
    }
  }

  /// The symbol after the dial's current one, wrapping round; a blank dial starts at the first.
  public func next(after dial: Int) -> Int {
    guard let symbol = dials[dial] else { return 0 }
    return (symbol + 1) % lock.level.symbols
  }

  /// Whether a clue is true of the dials now; a clue that reads a blank dial is not yet true.
  public func holds(_ clue: KeysClue) -> Bool {
    let code = dials.compactMap(\.self)
    guard code.count == dials.count else { return false }
    return clue.holds(code)
  }

  /// How many of one half's clues are true now.
  public func happy(_ half: KeysHalf) -> Int {
    lock.clues(half).filter(holds).count
  }

  /// Every clue of both halves is true, which only the lock's code makes so.
  public var isOpen: Bool {
    happy(.first) == lock.first.count && happy(.second) == lock.second.count
  }
}
