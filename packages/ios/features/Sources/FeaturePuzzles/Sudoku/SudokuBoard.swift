import PuzzlesInterface

/// The board both partners see: the puzzle, then every move of the round replayed in order. A
/// later move wins over an earlier one on the same cell, whoever made it.
public struct SudokuBoard: Equatable, Sendable {
  /// A digit a partner wrote, and whose it is.
  public struct Entry: Equatable, Sendable {
    public let digit: Int
    public let by: String
  }

  public let puzzle: SudokuPuzzle
  public private(set) var entries: [Int: Entry] = [:]
  /// Pencil marks by cell, shared by both.
  public private(set) var marks: [Int: Set<Int>] = [:]

  public init(puzzle: SudokuPuzzle) {
    self.puzzle = puzzle
  }

  public init(puzzle: SudokuPuzzle, moves: [PuzzleMove]) {
    self.puzzle = puzzle
    for move in moves {
      apply(move)
    }
  }

  /// A move that does not fit the board (a given cell, a digit out of range) changes nothing: it
  /// may come from a phone with a newer game.
  public mutating func apply(_ move: PuzzleMove) {
    guard let cell = move.arg(0), (0..<SudokuGrid.count).contains(cell), !puzzle.isGiven(cell)
    else { return }
    let digit = move.arg(1).flatMap { (1...9).contains($0) ? $0 : nil }
    switch move.kind {
    case .set:
      guard let digit else { return }
      entries[cell] = Entry(digit: digit, by: move.by)
    case .clear:
      entries[cell] = nil
      marks[cell] = nil
    case .mark:
      guard let digit else { return }
      marks[cell, default: []].insert(digit)
    case .unmark:
      guard let digit else { return }
      marks[cell]?.remove(digit)
      if marks[cell]?.isEmpty == true { marks[cell] = nil }
    case .start, .place, .lift:
      return
    }
  }

  /// What is written in each cell: the givens, then the entries.
  public var grid: SudokuGrid {
    var grid = puzzle.givens
    for (cell, entry) in entries {
      grid[cell] = entry.digit
    }
    return grid
  }

  public func digit(at cell: Int) -> Int { grid[cell] }

  /// The marks worth showing in a cell: none once it has a digit, and none that a digit in the
  /// same row, column or box already rules out.
  public func shownMarks(at cell: Int) -> Set<Int> {
    let grid = grid
    guard grid[cell] == 0, let held = marks[cell] else { return [] }
    let ruledOut = Set(SudokuGrid.peers[cell].map { grid[$0] })
    return held.subtracting(ruledOut)
  }

  /// Cells clashing with a peer: shown softly, never refused.
  public var clashes: Set<Int> { grid.clashes }

  /// Entries that differ from the solution: what the cat finds when asked.
  public var wrong: Set<Int> {
    Set(entries.filter { puzzle.solution[$0.key] != $0.value.digit }.keys)
  }

  public var isSolved: Bool { grid == puzzle.solution }

  public var empties: Int { SudokuGrid.count - grid.filled }

  /// How many of `digit` are on the board, so a digit with all nine placed can be shown done.
  public func count(of digit: Int) -> Int { grid.cells.count { $0 == digit } }

  /// Rows, columns and boxes that are full and right, as indices into `SudokuGrid.units`.
  public var finishedUnits: Set<Int> {
    let grid = grid
    let solution = puzzle.solution
    return Set(
      SudokuGrid.units.indices.filter { index in
        SudokuGrid.units[index].allSatisfy { grid[$0] == solution[$0] }
      })
  }
}
