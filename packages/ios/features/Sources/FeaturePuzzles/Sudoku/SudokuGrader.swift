/// Solves the way a person does without guessing, to tell how hard a puzzle feels.
enum SudokuGrader {
  /// The gentlest level whose steps solve the grid. A grid singles cannot finish is `tricky`.
  static func level(of grid: SudokuGrid) -> SudokuLevel {
    if solves(grid, hiddenSingles: false) { return .gentle }
    if solves(grid, hiddenSingles: true) { return .steady }
    return .tricky
  }

  /// Fills cells with only one candidate, and with `hiddenSingles` also digits with only one place
  /// left in a unit, until the grid is full or no step is left.
  static func solves(_ start: SudokuGrid, hiddenSingles: Bool) -> Bool {
    var grid = start
    while grid.filled < SudokuGrid.count {
      if let (cell, digit) = nakedSingle(grid) ?? (hiddenSingles ? hiddenSingle(grid) : nil) {
        grid[cell] = digit
      } else {
        return false
      }
    }
    return grid.clashes.isEmpty
  }

  /// The first empty cell with one candidate left, and that digit.
  static func nakedSingle(_ grid: SudokuGrid) -> (Int, Int)? {
    for cell in 0..<SudokuGrid.count where grid[cell] == 0 {
      let options = grid.candidates(cell)
      if options.nonzeroBitCount == 1 { return (cell, options.trailingZeroBitCount) }
    }
    return nil
  }

  /// The first digit that fits only one empty cell of some row, column or box.
  static func hiddenSingle(_ grid: SudokuGrid) -> (Int, Int)? {
    for unit in SudokuGrid.units {
      for digit in 1...9 where !unit.contains(where: { grid[$0] == digit }) {
        let places = unit.filter { grid[$0] == 0 && grid.candidates($0) & (1 << digit) != 0 }
        if places.count == 1 { return (places[0], digit) }
      }
    }
    return nil
  }
}
