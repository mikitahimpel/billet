/// Solves by trying digits, the most constrained cell first. Used to make puzzles and to prove that
/// each has exactly one solution.
enum SudokuSolver {
  /// Up to `limit` solutions; two is enough to know a puzzle is not unique.
  static func solutions(of grid: SudokuGrid, limit: Int) -> [SudokuGrid] {
    var search = Search(grid)
    guard search.isConsistent else { return [] }
    var found: [SudokuGrid] = []
    search.run(limit: limit, found: &found, order: nil)
    return found
  }

  static func isUnique(_ grid: SudokuGrid) -> Bool {
    solutions(of: grid, limit: 2).count == 1
  }

  /// A full grid, different for every seed: digits are tried in an order the seed shuffles.
  static func filled(random: inout SeededGenerator) -> SudokuGrid {
    var search = Search(.empty)
    var found: [SudokuGrid] = []
    let order = random.shuffled(Array(1...9))
    search.run(limit: 1, found: &found, order: order)
    return found[0]
  }

  /// Row, column and box masks kept as digits go in, so a cell's candidates are three ORs.
  private struct Search {
    var grid: SudokuGrid
    var rows = [Int](repeating: 0, count: 9)
    var columns = [Int](repeating: 0, count: 9)
    var boxes = [Int](repeating: 0, count: 9)
    var isConsistent = true

    init(_ grid: SudokuGrid) {
      self.grid = grid
      for cell in 0..<SudokuGrid.count where grid[cell] != 0 {
        let bit = 1 << grid[cell]
        let (r, c, b) = Self.place(cell)
        if (rows[r] | columns[c] | boxes[b]) & bit != 0 { isConsistent = false }
        rows[r] |= bit
        columns[c] |= bit
        boxes[b] |= bit
      }
    }

    static func place(_ cell: Int) -> (Int, Int, Int) {
      (SudokuGrid.row(of: cell), SudokuGrid.column(of: cell), SudokuGrid.box(of: cell))
    }

    mutating func run(limit: Int, found: inout [SudokuGrid], order: [Int]?) {
      guard found.count < limit else { return }
      guard let (cell, options) = mostConstrained() else {
        found.append(grid)
        return
      }
      let (r, c, b) = Self.place(cell)
      for digit in order ?? Array(1...9) where options & (1 << digit) != 0 {
        let bit = 1 << digit
        grid[cell] = digit
        rows[r] |= bit
        columns[c] |= bit
        boxes[b] |= bit
        run(limit: limit, found: &found, order: order)
        rows[r] &= ~bit
        columns[c] &= ~bit
        boxes[b] &= ~bit
        grid[cell] = 0
        if found.count >= limit { return }
      }
    }

    /// The empty cell with the fewest candidates; nil when the grid is full. A cell with none
    /// comes back with an empty set, so the caller backs out at once.
    private func mostConstrained() -> (Int, Int)? {
      var best: (Int, Int)?
      var bestCount = 10
      for cell in 0..<SudokuGrid.count where grid[cell] == 0 {
        let (r, c, b) = Self.place(cell)
        let options = SudokuGrid.allDigits & ~(rows[r] | columns[c] | boxes[b])
        let count = options.nonzeroBitCount
        if count < bestCount {
          best = (cell, options)
          bestCount = count
          if count <= 1 { break }
        }
      }
      return best
    }
  }
}
