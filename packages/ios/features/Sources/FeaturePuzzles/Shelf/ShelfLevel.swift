/// A square of the shelf, `y` growing downwards: row 0 is the top, where the cat's nook is.
public struct ShelfCell: Hashable, Sendable, Comparable {
  public let x: Int
  public let y: Int

  public init(x: Int, y: Int) {
    self.x = x
    self.y = y
  }

  public static func < (a: ShelfCell, b: ShelfCell) -> Bool { (a.y, a.x) < (b.y, b.x) }

  var neighbours: [ShelfCell] {
    [
      ShelfCell(x: x + 1, y: y), ShelfCell(x: x - 1, y: y),
      ShelfCell(x: x, y: y + 1), ShelfCell(x: x, y: y - 1),
    ]
  }
}

/// A thing's outline as squares, pushed against the top and the left, in reading order.
public struct ShelfShape: Hashable, Sendable {
  public let cells: [ShelfCell]

  public init(_ cells: some Sequence<ShelfCell>) {
    let all = Set(cells)
    let left = all.map(\.x).min() ?? 0
    let top = all.map(\.y).min() ?? 0
    self.cells = all.map { ShelfCell(x: $0.x - left, y: $0.y - top) }.sorted()
  }

  public var width: Int { (cells.map(\.x).max() ?? -1) + 1 }
  public var height: Int { (cells.map(\.y).max() ?? -1) + 1 }

  /// The outline after so many quarter turns clockwise.
  public func turned(_ quarters: Int) -> ShelfShape {
    var shape = self
    for _ in 0..<(((quarters % 4) + 4) % 4) {
      shape = ShelfShape(shape.cells.map { ShelfCell(x: -$0.y, y: $0.x) })
    }
    return shape
  }
}

/// Whose thing it is. `first` is whoever opened the round.
public enum ShelfOwner: Equatable, Sendable {
  case first, second
}

/// What lies on the shelf. Each is drawn as its own picture; the shape is the generator's.
public enum ShelfThing: String, CaseIterable, Sendable {
  case yarn, mug, plant, books, lamp, box, frame, radio, camera, gift, teddy, guitar, records
  case cushion
}

public struct ShelfPiece: Identifiable, Equatable, Sendable {
  public let id: Int
  public let thing: ShelfThing
  public let owner: ShelfOwner
  /// The outline as it fits the made solution.
  public let shape: ShelfShape
  /// Quarter turns the piece is handed over with, so the tray does not give the answer away.
  public let handed: Int
}

/// One shelf: a grid, the square the cat jumps up from, the nook she wants to reach at the top,
/// and the things of both partners. Made from a seed the same way on both phones.
///
/// It is made backwards: first a way up for the cat, then everything else cut into things, so
/// every shelf can be packed with a way left free.
public struct ShelfLevel: Equatable, Sendable {
  public let seed: UInt64
  public let width: Int
  public let height: Int
  /// On the bottom row: where the cat comes in.
  public let door: ShelfCell
  /// On the top row: where the cat wants to nap.
  public let nook: ShelfCell
  public let pieces: [ShelfPiece]
  /// Where each piece lies in the made solution, as its turns and top-left square.
  public let solution: [Int: ShelfPlacement]

  public func piece(_ id: Int) -> ShelfPiece? { pieces.first { $0.id == id } }

  public func contains(_ cell: ShelfCell) -> Bool {
    (0..<width).contains(cell.x) && (0..<height).contains(cell.y)
  }

  public static let width = 6
  public static let height = 8
  /// What a cut aims for: things of three to five squares. One that runs out of room stays
  /// smaller; a lone square left over is a ball of yarn.
  static let sizes = 3...5

  /// `w-<seed in hex>`, the room's name for the round.
  public var roundID: String { Self.roundID(seed: seed) }

  public static func roundID(seed: UInt64) -> String {
    let hex = String(seed, radix: 16)
    return "w-\(String(repeating: "0", count: 16 - hex.count))\(hex)"
  }

  public static func parse(roundID: String) -> UInt64? {
    let parts = roundID.split(separator: "-")
    guard parts.count == 2, parts[0] == "w", parts[1].count == 16 else { return nil }
    return UInt64(parts[1], radix: 16)
  }

  public static func make(seed: UInt64) -> ShelfLevel {
    var random = SeededGenerator(seed: seed)
    let path = climb(random: &random)
    let groups = cut(around: Set(path), random: &random)
    let owners = share(groups)
    let things = random.shuffled(ShelfThing.allCases.filter { $0 != .yarn })
    var pieces: [ShelfPiece] = []
    var solution: [Int: ShelfPlacement] = [:]
    for (index, cells) in groups.enumerated() {
      let shape = ShelfShape(cells)
      let thing = cells.count == 1 ? .yarn : things[index % things.count]
      let handed = random.below(4)
      pieces.append(
        ShelfPiece(id: index + 1, thing: thing, owner: owners[index], shape: shape, handed: handed))
      let corner = ShelfCell(x: cells.map(\.x).min()!, y: cells.map(\.y).min()!)
      solution[index + 1] = ShelfPlacement(turns: 0, at: corner)
    }
    return ShelfLevel(
      seed: seed, width: width, height: height, door: path.first!, nook: path.last!,
      pieces: pieces, solution: solution)
  }

  /// The cat's way from the bottom row to the top: up one row at a time, with a run sideways
  /// before each step up, never back on itself.
  private static func climb(random: inout SeededGenerator) -> [ShelfCell] {
    var x = random.below(width)
    var path = [ShelfCell(x: x, y: height - 1)]
    for y in stride(from: height - 1, through: 0, by: -1) {
      if y < height - 1 { path.append(ShelfCell(x: x, y: y)) }
      // Every other row walks sideways, so the way bends without filling the shelf.
      guard y > 0, y % 2 == 1 else { continue }
      let target = random.below(width)
      while x != target {
        x += target > x ? 1 : -1
        path.append(ShelfCell(x: x, y: y))
      }
    }
    return path
  }

  /// Everything off the way, cut into things that each hold together.
  private static func cut(
    around path: Set<ShelfCell>, random: inout SeededGenerator
  ) -> [[ShelfCell]] {
    var free = Set(
      (0..<height).flatMap { y in (0..<width).map { ShelfCell(x: $0, y: y) } }
    ).subtracting(path)
    var groups: [[ShelfCell]] = []
    for seed in random.shuffled(free.sorted()) where free.contains(seed) {
      let size = sizes.lowerBound + random.below(sizes.count)
      var group = [seed]
      free.remove(seed)
      while group.count < size {
        let edge = group.flatMap(\.neighbours).filter { free.contains($0) }
        guard !edge.isEmpty else { break }
        let next = edge.sorted()[random.below(edge.count)]
        group.append(next)
        free.remove(next)
      }
      groups.append(group)
    }
    return absorbLoneSquares(groups)
  }

  /// A square left alone joins a neighbour that still has room; one with none stays a yarn ball.
  private static func absorbLoneSquares(_ cut: [[ShelfCell]]) -> [[ShelfCell]] {
    var groups = cut
    for index in groups.indices where groups[index].count == 1 {
      let lone = groups[index][0]
      let host = groups.indices.first { other in
        other != index && groups[other].count > 1 && groups[other].count < sizes.upperBound
          && groups[other].contains { lone.neighbours.contains($0) }
      }
      if let host {
        groups[host].append(lone)
        groups[index] = []
      }
    }
    return groups.filter { !$0.isEmpty }
  }

  /// Half the squares each: the biggest thing left goes to whoever has fewer squares so far.
  private static func share(_ groups: [[ShelfCell]]) -> [ShelfOwner] {
    var owners = [ShelfOwner](repeating: .first, count: groups.count)
    var squares = (first: 0, second: 0)
    let bySize = groups.indices.sorted { (groups[$1].count, $0) < (groups[$0].count, $1) }
    for index in bySize {
      if squares.first <= squares.second {
        owners[index] = .first
        squares.first += groups[index].count
      } else {
        owners[index] = .second
        squares.second += groups[index].count
      }
    }
    return owners
  }
}

/// How a piece lies: turned so many quarter turns from its made outline, its top-left square at `at`.
public struct ShelfPlacement: Equatable, Hashable, Sendable {
  public let turns: Int
  public let at: ShelfCell

  public init(turns: Int, at: ShelfCell) {
    self.turns = ((turns % 4) + 4) % 4
    self.at = at
  }
}
