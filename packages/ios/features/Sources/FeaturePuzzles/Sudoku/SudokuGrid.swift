/// A nine-by-nine grid as 81 digits in reading order, 0 for an empty cell.
public struct SudokuGrid: Equatable, Hashable, Sendable {
  public static let side = 9
  public static let count = 81

  public var cells: [Int]

  public init(_ cells: [Int]) {
    precondition(cells.count == Self.count, "a sudoku grid has 81 cells")
    self.cells = cells
  }

  public static let empty = SudokuGrid(Array(repeating: 0, count: count))

  public subscript(cell: Int) -> Int {
    get { cells[cell] }
    set { cells[cell] = newValue }
  }

  public var filled: Int { cells.count { $0 != 0 } }

  public static func row(of cell: Int) -> Int { cell / side }
  public static func column(of cell: Int) -> Int { cell % side }
  public static func box(of cell: Int) -> Int { (row(of: cell) / 3) * 3 + column(of: cell) / 3 }

  /// The 27 rows, columns and boxes, each as its nine cells.
  public static let units: [[Int]] = {
    let rows = (0..<side).map { r in (0..<side).map { r * side + $0 } }
    let columns = (0..<side).map { c in (0..<side).map { $0 * side + c } }
    let boxes = (0..<side).map { b in
      (0..<side).map { i in ((b / 3) * 3 + i / 3) * side + (b % 3) * 3 + i % 3 }
    }
    return rows + columns + boxes
  }()

  /// For each cell, the 20 others that share its row, column or box.
  public static let peers: [[Int]] = (0..<count).map { cell in
    var seen = Set<Int>()
    for unit in units where unit.contains(cell) {
      seen.formUnion(unit)
    }
    seen.remove(cell)
    return seen.sorted()
  }

  /// Cells whose digit another cell of the same row, column or box also holds.
  public var clashes: Set<Int> {
    var found = Set<Int>()
    for cell in 0..<Self.count where cells[cell] != 0 {
      if Self.peers[cell].contains(where: { cells[$0] == cells[cell] }) { found.insert(cell) }
    }
    return found
  }

  /// The digits a cell may still take given its peers, as a bit set (bit 1 for 1 … bit 9 for 9).
  func candidates(_ cell: Int) -> Int {
    var used = 0
    for peer in Self.peers[cell] {
      used |= 1 << cells[peer]
    }
    return Self.allDigits & ~used
  }

  static let allDigits = 0b11_1111_1110
}
