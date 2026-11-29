import PuzzlesInterface

/// The shelf as both partners see it: every move of the round replayed in order. A piece is put
/// down only where it fits: inside the shelf, on no other thing, and off the cat's door and nook.
public struct ShelfBoard: Equatable, Sendable {
  public enum Problem: Equatable, Sendable {
    case sticksOut, onTop, blocksDoor, blocksNook
  }

  public let level: ShelfLevel
  public private(set) var placed: [Int: ShelfPlacement] = [:]

  public init(level: ShelfLevel) {
    self.level = level
  }

  public init(level: ShelfLevel, moves: [PuzzleMove]) {
    self.level = level
    for move in moves {
      apply(move)
    }
  }

  /// A move that does not fit any more (the partner put something there first) changes nothing,
  /// and the piece stays in its owner's hand.
  public mutating func apply(_ move: PuzzleMove) {
    guard let id = move.arg(0), let piece = level.piece(id) else { return }
    switch move.kind {
    case .place:
      guard let x = move.arg(1), let y = move.arg(2), let turns = move.arg(3) else { return }
      let placement = ShelfPlacement(turns: turns, at: ShelfCell(x: x, y: y))
      if problem(piece, placement) == nil { placed[id] = placement }
    case .lift:
      placed[id] = nil
    case .start, .set, .clear, .mark, .unmark:
      return
    }
  }

  public func cells(of piece: ShelfPiece, _ placement: ShelfPlacement) -> [ShelfCell] {
    piece.shape.turned(placement.turns).cells.map {
      ShelfCell(x: $0.x + placement.at.x, y: $0.y + placement.at.y)
    }
  }

  /// Which piece covers each square.
  public var covered: [ShelfCell: Int] {
    var covered: [ShelfCell: Int] = [:]
    for (id, placement) in placed {
      guard let piece = level.piece(id) else { continue }
      for cell in cells(of: piece, placement) {
        covered[cell] = id
      }
    }
    return covered
  }

  /// Why the piece cannot lie there, or nil when it can. The piece's own place, if it lies
  /// somewhere already, does not count against it.
  public func problem(_ piece: ShelfPiece, _ placement: ShelfPlacement) -> Problem? {
    let squares = cells(of: piece, placement)
    if !squares.allSatisfy(level.contains) { return .sticksOut }
    if squares.contains(level.door) { return .blocksDoor }
    if squares.contains(level.nook) { return .blocksNook }
    let covered = covered
    if squares.contains(where: { covered[$0].map { $0 != piece.id } ?? false }) { return .onTop }
    return nil
  }

  /// Where the piece goes when a finger lands on `cell`: the first of its squares in reading order
  /// that puts it somewhere it fits. When none does, the reason told is that of a try inside the
  /// shelf if there is one, since "it sticks out" hides the door or the thing in the way.
  public func placement(
    of piece: ShelfPiece, turns: Int, tapped cell: ShelfCell
  ) -> (ShelfPlacement, Problem?) {
    let shape = piece.shape.turned(turns)
    let tries = shape.cells.map {
      ShelfPlacement(turns: turns, at: ShelfCell(x: cell.x - $0.x, y: cell.y - $0.y))
    }
    let problems = tries.map { problem(piece, $0) }
    if let fits = problems.firstIndex(where: { $0 == nil }) { return (tries[fits], nil) }
    let told = problems.firstIndex { $0 != .sticksOut } ?? 0
    guard tries.indices.contains(told) else {
      let corner = ShelfPlacement(turns: turns, at: cell)
      return (corner, problem(piece, corner))
    }
    return (tries[told], problems[told])
  }

  public var loose: [ShelfPiece] { level.pieces.filter { placed[$0.id] == nil } }

  /// Every free square the cat can reach from the door, stepping up, down or sideways.
  public var reach: Set<ShelfCell> {
    let covered = covered
    var seen: Set<ShelfCell> = [level.door]
    var queue = [level.door]
    while let cell = queue.popLast() {
      for next in cell.neighbours where level.contains(next) && covered[next] == nil {
        if seen.insert(next).inserted { queue.append(next) }
      }
    }
    return seen
  }

  public var hasWayUp: Bool { reach.contains(level.nook) }

  /// Everything is on the shelf and the cat can still get to the top.
  public var isDone: Bool { loose.isEmpty && hasWayUp }

  /// The cat's way up once done: the shortest walk from the door to the nook, for the climb.
  public var climb: [ShelfCell] {
    let covered = covered
    var from: [ShelfCell: ShelfCell] = [:]
    var seen: Set<ShelfCell> = [level.door]
    var queue = [level.door]
    var head = 0
    while head < queue.count {
      let cell = queue[head]
      head += 1
      if cell == level.nook { break }
      for next in cell.neighbours where level.contains(next) && covered[next] == nil {
        if seen.insert(next).inserted {
          from[next] = cell
          queue.append(next)
        }
      }
    }
    guard seen.contains(level.nook) else { return [] }
    var way = [level.nook]
    while let previous = from[way[0]] {
      way.insert(previous, at: 0)
    }
    return way
  }
}
