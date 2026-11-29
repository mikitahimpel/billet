import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

@Suite struct SudokuPuzzleTests {
  @Test(arguments: SudokuLevel.allCases)
  func everyPuzzleHasExactlyOneSolutionThatFitsItsGivens(level: SudokuLevel) {
    for seed in UInt64(1)...6 {
      let puzzle = SudokuPuzzle.make(seed: seed, level: level)
      #expect(SudokuSolver.solutions(of: puzzle.givens, limit: 2) == [puzzle.solution])
      #expect(puzzle.solution.clashes.isEmpty)
      #expect(puzzle.solution.filled == 81)
      for cell in 0..<81 where puzzle.givens[cell] != 0 {
        #expect(puzzle.givens[cell] == puzzle.solution[cell])
      }
    }
  }

  @Test func theSameSeedAndLevelMakeTheSamePuzzle() {
    #expect(
      SudokuPuzzle.make(seed: 42, level: .steady) == SudokuPuzzle.make(seed: 42, level: .steady))
    #expect(
      SudokuPuzzle.make(seed: 42, level: .steady) != SudokuPuzzle.make(seed: 43, level: .steady))
  }

  /// Pins the generator: a change to it would hand partners on two builds different boards.
  @Test func theGeneratorIsPinned() {
    let puzzle = SudokuPuzzle.make(seed: 7, level: .gentle)
    #expect(Array(puzzle.solution.cells.prefix(9)) == Self.pinnedFirstRow)
    #expect(puzzle.givens.filled == Self.pinnedGivens)
  }

  static let pinnedFirstRow = [3, 7, 6, 2, 8, 9, 1, 5, 4]
  static let pinnedGivens = 37

  @Test func givensAreSymmetricUnderAHalfTurn() {
    let givens = SudokuPuzzle.make(seed: 9, level: .tricky).givens
    for cell in 0..<81 {
      #expect((givens[cell] == 0) == (givens[80 - cell] == 0))
    }
  }

  @Test(arguments: SudokuLevel.allCases)
  func mostPuzzlesGradeAtTheirLevel(level: SudokuLevel) {
    let graded = (UInt64(100)...109).map {
      SudokuGrader.level(of: SudokuPuzzle.make(seed: $0, level: level).givens)
    }
    #expect(graded.allSatisfy { $0 <= level })
    #expect(graded.count { $0 == level } >= 8)
  }

  @Test func gentlerLevelsGiveMoreDigits() {
    let givens = SudokuLevel.allCases.map { SudokuPuzzle.make(seed: 5, level: $0).givens.filled }
    #expect(givens == givens.sorted(by: >))
  }

  @Test func aRoundIdNamesItsSeedAndLevel() {
    let id = SudokuPuzzle.roundID(seed: 0xdead_beef, level: .tricky)
    #expect(id == "s-t-00000000deadbeef")
    let parsed = SudokuPuzzle.parse(roundID: id)
    #expect(parsed?.seed == 0xdead_beef)
    #expect(parsed?.level == .tricky)
  }

  @Test(arguments: [
    "s-x-00000000deadbeef", "w-00000000deadbeef", "s-t-beef", "s-t-zzzzzzzzzzzzzzzz",
  ])
  func anIdThisBuildCannotReadIsNil(id: String) {
    #expect(SudokuPuzzle.parse(roundID: id) == nil)
  }

  @Test func aGridWithTwoSolutionsIsNotUnique() {
    var grid = SudokuPuzzle.make(seed: 3, level: .gentle).solution
    // A full grid less four digits at the corners of a rectangle on two rows, two columns and two
    // boxes, holding two digits crosswise, can be filled both ways.
    let (a, b) = Self.swappableRectangle(in: grid)
    for cell in a + b { grid[cell] = 0 }
    #expect(!SudokuSolver.isUnique(grid))
  }

  private static func swappableRectangle(in grid: SudokuGrid) -> ([Int], [Int]) {
    for r1 in 0..<9 {
      for r2 in (r1 + 1)..<9 where r1 / 3 == r2 / 3 {
        for c1 in 0..<9 {
          for c2 in (c1 + 1)..<9 where c1 / 3 != c2 / 3 {
            let p = (grid[r1 * 9 + c1], grid[r1 * 9 + c2])
            if grid[r2 * 9 + c1] == p.1 && grid[r2 * 9 + c2] == p.0 {
              return ([r1 * 9 + c1, r1 * 9 + c2], [r2 * 9 + c1, r2 * 9 + c2])
            }
          }
        }
      }
    }
    return ([], [])
  }
}

@Suite struct SudokuBoardTests {
  private let puzzle = SudokuPuzzle.make(seed: 11, level: .gentle)

  private var empty: Int { (0..<81).first { puzzle.givens[$0] == 0 }! }

  private func move(_ kind: PuzzleMove.Kind, _ args: [Int], by: String = "me") -> PuzzleMove {
    PuzzleMove(id: "\(kind)\(args)", by: by, kind: kind, args: args)
  }

  @Test func theLaterDigitWinsAndRemembersWhoseItIs() {
    let board = SudokuBoard(
      puzzle: puzzle, moves: [move(.set, [empty, 3]), move(.set, [empty, 4], by: "them")])
    #expect(board.entries[empty] == SudokuBoard.Entry(digit: 4, by: "them"))
  }

  @Test func aGivenCannotBeWrittenOver() {
    let given = (0..<81).first { puzzle.givens[$0] != 0 }!
    let board = SudokuBoard(
      puzzle: puzzle, moves: [move(.set, [given, 9]), move(.clear, [given])])
    #expect(board.digit(at: given) == puzzle.givens[given])
    #expect(board.entries.isEmpty)
  }

  @Test(arguments: [[-1, 1], [81, 1], [0, 0], [0, 10], []])
  func aMoveOutOfRangeChangesNothing(args: [Int]) {
    let cell = args.first.map { $0 == 0 ? empty : $0 }
    let fixed = cell.map { [$0] + args.dropFirst() } ?? []
    #expect(SudokuBoard(puzzle: puzzle, moves: [move(.set, fixed)]).entries.isEmpty)
  }

  @Test func clearTakesTheDigitAndTheMarks() {
    let board = SudokuBoard(
      puzzle: puzzle,
      moves: [move(.mark, [empty, 2]), move(.set, [empty, 3]), move(.clear, [empty])])
    #expect(board.entries[empty] == nil)
    #expect(board.marks[empty] == nil)
  }

  @Test func marksHideUnderADigitAndWhenAPeerRulesThemOut() {
    let peerDigit = SudokuGrid.peers[empty].map { puzzle.givens[$0] }.first { $0 != 0 }!
    let free = (1...9).first { digit in
      !SudokuGrid.peers[empty].contains { puzzle.givens[$0] == digit }
    }!
    var board = SudokuBoard(
      puzzle: puzzle, moves: [move(.mark, [empty, peerDigit]), move(.mark, [empty, free])])
    #expect(board.shownMarks(at: empty) == [free])
    board.apply(move(.set, [empty, free]))
    #expect(board.shownMarks(at: empty).isEmpty)
  }

  @Test func aWrongDigitIsFoundOnlyAgainstTheSolution() {
    let wrongDigit = puzzle.solution[empty] % 9 + 1
    let board = SudokuBoard(puzzle: puzzle, moves: [move(.set, [empty, wrongDigit])])
    #expect(board.wrong == [empty])
    #expect(!board.isSolved)
  }

  @Test func theSolutionWrittenInSolvesTheBoard() {
    let moves = (0..<81).filter { puzzle.givens[$0] == 0 }.map {
      move(.set, [$0, puzzle.solution[$0]])
    }
    let board = SudokuBoard(puzzle: puzzle, moves: moves)
    #expect(board.isSolved)
    #expect(board.finishedUnits.count == 27)
    #expect(board.empties == 0)
  }
}
