/// How much thinking a puzzle asks for, measured by what a person needs to solve it without
/// guessing.
public enum SudokuLevel: String, CaseIterable, Sendable, Comparable {
  /// Every step is a cell with only one digit left.
  case gentle
  /// Some steps need a digit with only one place left in a row, column or box.
  case steady
  /// Singles alone get stuck somewhere: a pencil mark or a talk is needed.
  case tricky

  /// The letter in a round id.
  var code: String {
    switch self {
    case .gentle: "g"
    case .steady: "s"
    case .tricky: "t"
    }
  }

  init?(code: Substring) {
    guard let level = Self.allCases.first(where: { $0.code == code }) else { return nil }
    self = level
  }

  /// Fewest givens the maker stops at. Fewer givens make a longer sitting, not a harder rule.
  var fewestGivens: Int {
    switch self {
    case .gentle: 38
    case .steady: 30
    case .tricky: 24
    }
  }

  private var rank: Int {
    switch self {
    case .gentle: 0
    case .steady: 1
    case .tricky: 2
    }
  }

  public static func < (a: SudokuLevel, b: SudokuLevel) -> Bool { a.rank < b.rank }
}

/// A puzzle with its one solution, made the same way on both phones from a seed and a level.
public struct SudokuPuzzle: Equatable, Sendable {
  public let seed: UInt64
  public let level: SudokuLevel
  public let givens: SudokuGrid
  public let solution: SudokuGrid

  public init(seed: UInt64, level: SudokuLevel, givens: SudokuGrid, solution: SudokuGrid) {
    self.seed = seed
    self.level = level
    self.givens = givens
    self.solution = solution
  }

  public func isGiven(_ cell: Int) -> Bool { givens[cell] != 0 }

  /// `s-<level>-<seed in hex>`: what the room calls the round, and all a phone needs to make it.
  public var roundID: String { Self.roundID(seed: seed, level: level) }

  public static func roundID(seed: UInt64, level: SudokuLevel) -> String {
    let hex = String(seed, radix: 16)
    return "s-\(level.code)-\(String(repeating: "0", count: 16 - hex.count))\(hex)"
  }

  /// The seed and level a round id names; nil for an id this build cannot read.
  public static func parse(roundID: String) -> (seed: UInt64, level: SudokuLevel)? {
    let parts = roundID.split(separator: "-")
    guard parts.count == 3, parts[0] == "s", let level = SudokuLevel(code: parts[1]),
      parts[2].count == 16, let seed = UInt64(parts[2], radix: 16)
    else { return nil }
    return (seed, level)
  }

  /// Tries this many grids for a level before taking the closest one made.
  static let attempts = 24

  /// The same puzzle for the same seed and level, on every phone and every launch. Its givens are
  /// symmetric under a half turn, as printed puzzles are, and it has exactly one solution.
  public static func make(seed: UInt64, level: SudokuLevel) -> SudokuPuzzle {
    var random = SeededGenerator(seed: seed)
    var closest: (puzzle: SudokuPuzzle, level: SudokuLevel)?
    for _ in 0..<attempts {
      let solution = SudokuSolver.filled(random: &random)
      let givens = carve(solution, level: level, random: &random)
      let made = SudokuPuzzle(seed: seed, level: level, givens: givens, solution: solution)
      // Carving never makes a grid harder than the level, so the closest is the hardest made.
      let graded = SudokuGrader.level(of: givens)
      if graded == level { return made }
      if closest.map({ graded > $0.level }) ?? true { closest = (made, graded) }
    }
    return closest!.puzzle
  }

  /// Takes digits out in pairs opposite each other while the puzzle stays unique and no harder
  /// than the level, until it reaches the level's fewest givens or nothing more can go.
  private static func carve(
    _ solution: SudokuGrid, level: SudokuLevel, random: inout SeededGenerator
  ) -> SudokuGrid {
    var grid = solution
    let order = random.shuffled(Array(0...40))
    for cell in order {
      guard grid.filled > level.fewestGivens else { break }
      let twin = SudokuGrid.count - 1 - cell
      let before = grid
      grid[cell] = 0
      grid[twin] = 0
      let keeps = SudokuSolver.isUnique(grid) && SudokuGrader.level(of: grid) <= level
      if !keeps { grid = before }
    }
    return grid
  }
}
