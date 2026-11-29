import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

@Suite struct ShelfLevelTests {
  private static let seeds = UInt64(1)...200

  @Test func everyShelfCanBePackedWithAWayLeftUp() {
    for seed in Self.seeds {
      let level = ShelfLevel.make(seed: seed)
      var board = ShelfBoard(level: level)
      for piece in level.pieces {
        let placement = level.solution[piece.id]!
        #expect(board.problem(piece, placement) == nil, "seed \(seed), piece \(piece.id)")
        board.apply(
          PuzzleMove(
            id: "\(piece.id)", by: "me", kind: .place,
            args: [piece.id, placement.at.x, placement.at.y, placement.turns]))
      }
      #expect(board.isDone, "seed \(seed)")
      #expect(board.climb.first == level.door)
      #expect(board.climb.last == level.nook)
    }
  }

  @Test func theDoorIsOnTheBottomRowAndTheNookOnTheTop() {
    for seed in Self.seeds {
      let level = ShelfLevel.make(seed: seed)
      #expect(level.door.y == level.height - 1)
      #expect(level.nook.y == 0)
    }
  }

  @Test func everyThingHoldsTogetherAndIsAtMostFiveSquares() {
    for seed in Self.seeds {
      for piece in ShelfLevel.make(seed: seed).pieces {
        #expect((1...5).contains(piece.shape.cells.count))
        #expect(Self.isConnected(piece.shape.cells), "seed \(seed), piece \(piece.id)")
        #expect((piece.shape.cells.count == 1) == (piece.thing == .yarn))
      }
    }
  }

  @Test func eachHandHoldsAboutHalfTheSquares() {
    for seed in Self.seeds {
      let pieces = ShelfLevel.make(seed: seed).pieces
      let first = pieces.filter { $0.owner == .first }.map(\.shape.cells.count).reduce(0, +)
      let second = pieces.filter { $0.owner == .second }.map(\.shape.cells.count).reduce(0, +)
      #expect(abs(first - second) <= 5, "seed \(seed)")
      #expect(pieces.contains { $0.owner == .first } && pieces.contains { $0.owner == .second })
    }
  }

  @Test func theSameSeedMakesTheSameShelf() {
    #expect(ShelfLevel.make(seed: 77) == ShelfLevel.make(seed: 77))
    #expect(ShelfLevel.make(seed: 77) != ShelfLevel.make(seed: 78))
  }

  @Test func aRoundIdNamesItsSeed() {
    #expect(ShelfLevel.roundID(seed: 0xbeef) == "w-000000000000beef")
    #expect(ShelfLevel.parse(roundID: "w-000000000000beef") == 0xbeef)
    #expect(ShelfLevel.parse(roundID: "s-g-000000000000beef") == nil)
  }

  @Test func fourQuarterTurnsGiveTheSameShape() {
    let shape = ShelfShape([ShelfCell(x: 0, y: 0), ShelfCell(x: 1, y: 0), ShelfCell(x: 1, y: 1)])
    #expect(shape.turned(4) == shape)
    #expect(shape.turned(1) != shape)
    #expect(shape.turned(-1) == shape.turned(3))
  }

  private static func isConnected(_ cells: [ShelfCell]) -> Bool {
    guard let first = cells.first else { return false }
    let all = Set(cells)
    var seen: Set<ShelfCell> = [first]
    var queue = [first]
    while let cell = queue.popLast() {
      for next in cell.neighbours where all.contains(next) && seen.insert(next).inserted {
        queue.append(next)
      }
    }
    return seen == all
  }
}

@Suite struct ShelfBoardTests {
  private let level = ShelfLevel.make(seed: 5)

  private func place(_ piece: ShelfPiece, _ placement: ShelfPlacement, by: String = "me")
    -> PuzzleMove
  {
    PuzzleMove(
      id: "p\(piece.id)\(placement.at)", by: by, kind: .place,
      args: [piece.id, placement.at.x, placement.at.y, placement.turns])
  }

  @Test func aPieceCannotLieOverTheDoorOrTheNook() {
    let piece = level.pieces[0]
    let board = ShelfBoard(level: level)
    let overDoor = ShelfPlacement(
      turns: 0,
      at: ShelfCell(
        x: level.door.x - piece.shape.cells[0].x, y: level.door.y - piece.shape.cells[0].y))
    #expect([.blocksDoor, .sticksOut].contains(board.problem(piece, overDoor)))
  }

  @Test func aPieceOutsideTheShelfSticksOut() {
    let piece = level.pieces[0]
    let board = ShelfBoard(level: level)
    #expect(
      board.problem(piece, ShelfPlacement(turns: 0, at: ShelfCell(x: level.width, y: 0)))
        == .sticksOut)
  }

  @Test func theSecondOfTwoMovesOntoTheSameSquaresIsDropped() {
    let a = level.pieces[0]
    let b = level.pieces[1]
    let spot = level.solution[a.id]!
    let board = ShelfBoard(
      level: level,
      moves: [place(a, spot), place(b, ShelfPlacement(turns: a.handed, at: spot.at), by: "them")])
    #expect(board.placed[a.id] == spot)
    #expect(
      board.problem(b, ShelfPlacement(turns: 0, at: spot.at)) == .onTop || board.placed[b.id] == nil
    )
  }

  @Test func aLiftTakesThePieceOff() {
    let a = level.pieces[0]
    let lift = PuzzleMove(id: "l", by: "them", kind: .lift, args: [a.id])
    let board = ShelfBoard(level: level, moves: [place(a, level.solution[a.id]!), lift])
    #expect(board.placed.isEmpty)
  }

  @Test func aPieceCanBeMovedToWhereItAlreadyPartlyLies() {
    let a = level.pieces[0]
    let spot = level.solution[a.id]!
    let board = ShelfBoard(level: level, moves: [place(a, spot)])
    #expect(board.problem(a, spot) == nil)
  }

  @Test func theFingerFindsTheSquareThatMakesThePieceFit() {
    let a = level.pieces.first { $0.shape.cells.count > 2 }!
    let spot = level.solution[a.id]!
    let board = ShelfBoard(level: level)
    let cells = board.cells(of: a, spot)
    let (found, problem) = board.placement(of: a, turns: 0, tapped: cells.last!)
    #expect(problem == nil)
    #expect(board.cells(of: a, found).contains(cells.last!))
  }

  @Test func everythingOnTheShelfWithTheWayClosedIsNotDone() {
    // One row of three: the door, a ball of yarn's only free square, the nook.
    let yarn = ShelfPiece(
      id: 1, thing: .yarn, owner: .first, shape: ShelfShape([ShelfCell(x: 0, y: 0)]), handed: 0)
    let level = ShelfLevel(
      seed: 0, width: 3, height: 1, door: ShelfCell(x: 0, y: 0), nook: ShelfCell(x: 2, y: 0),
      pieces: [yarn], solution: [:])
    let board = ShelfBoard(
      level: level, moves: [PuzzleMove(id: "b", by: "me", kind: .place, args: [1, 1, 0, 0])])
    #expect(board.loose.isEmpty)
    #expect(!board.hasWayUp)
    #expect(!board.isDone)
    #expect(board.climb.isEmpty)
  }
}
