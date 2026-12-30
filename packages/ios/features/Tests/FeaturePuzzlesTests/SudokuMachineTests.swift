import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

@Suite struct SudokuMachineTests {
  typealias M = SudokuMachine

  private static let seat = M.Seat(me: "me", salt: "salt")
  private static let seed: UInt64 = 21
  private static let puzzle = SudokuPuzzle.make(seed: seed, level: .gentle)

  private static func run(_ state: M.State, _ events: [M.Event]) -> (M.State, [M.Output]) {
    var state = state
    var outputs: [M.Output] = []
    for event in events {
      let (next, out) = M.transition(state, event)
      state = next
      outputs = out
    }
    return (state, outputs)
  }

  /// A board just made on this phone, its start acknowledged by the room.
  private static func playing() -> M.Play {
    let (making, started) = run(
      .closed, [.opened(seat), .fetched(nil), .chose(.gentle, seed: seed)])
    guard case .send(let round, let start) = started.last else { fatalError("no start sent") }
    let kept = PuzzleRound(
      game: .sudoku, id: round,
      moves: [PuzzleMove(id: start.id, n: 1, by: "me", kind: .start)])
    let (state, _) = run(making, [.kept(kept), .made(puzzle)])
    guard case .playing(let play) = state else { fatalError("not playing: \(state)") }
    return play
  }

  private static func play(_ state: M.State) -> M.Play? {
    if case .playing(let play) = state { play } else { nil }
  }

  private static var empty: Int { (0..<81).first { puzzle.givens[$0] == 0 }! }
  private static var given: Int { (0..<81).first { puzzle.givens[$0] != 0 }! }

  private static func sent(_ outputs: [M.Output]) -> [PuzzleMove] {
    outputs.compactMap { if case .send(_, let move) = $0 { move } else { nil } }
  }

  // MARK: Opening

  @Test func onlyOpeningLeavesClosed() {
    #expect(M.transition(.closed, .tapped(3)) == (.closed, []))
    #expect(M.transition(.closed, .opened(Self.seat)) == (.loading(Self.seat), [.fetch]))
  }

  @Test func aRoomWithNoBoardOffersTheChoice() {
    let (state, outputs) = Self.run(.closed, [.opened(Self.seat), .fetched(nil)])
    #expect(state == .choosing(M.Choosing(seat: Self.seat, last: nil, offline: false)))
    #expect(outputs.isEmpty)
  }

  @Test func anUnreachableRoomStillOffersTheChoice() {
    let (state, _) = Self.run(.closed, [.opened(Self.seat), .fetchFailed])
    #expect(state == .choosing(M.Choosing(seat: Self.seat, last: nil, offline: true)))
  }

  @Test func theRoomsBoardIsMadeFromItsId() {
    let id = SudokuPuzzle.roundID(seed: 5, level: .steady)
    let round = PuzzleRound(
      game: .sudoku, id: id, moves: [PuzzleMove(id: "a", n: 1, by: "them", kind: .start)])
    let (state, outputs) = Self.run(.closed, [.opened(Self.seat), .fetched(round)])
    guard case .making = state else {
      Issue.record("not making: \(state)")
      return
    }
    #expect(outputs == [.make(seed: 5, level: .steady)])
  }

  @Test func aBoardThisBuildCannotReadOffersTheChoice() {
    let round = PuzzleRound(game: .sudoku, id: "s-q-later", moves: [])
    let (state, _) = Self.run(.closed, [.opened(Self.seat), .fetched(round)])
    #expect(state == .choosing(M.Choosing(seat: Self.seat, last: nil, offline: false)))
  }

  @Test(arguments: [M.Event.tapped(0), .digit(3), .erased, .askedCat, .newPuzzle, .online])
  func loadingIgnoresPlay(event: M.Event) {
    #expect(M.transition(.loading(Self.seat), event) == (.loading(Self.seat), []))
  }

  @Test func choosingMakesTheBoardAndSendsItsStart() {
    let (state, outputs) = Self.run(
      .closed, [.opened(Self.seat), .fetched(nil), .chose(.gentle, seed: Self.seed)])
    guard case .making(let making) = state else {
      Issue.record("not making: \(state)")
      return
    }
    #expect(making.sync.round == Self.puzzle.roundID)
    #expect(outputs.first == .make(seed: Self.seed, level: .gentle))
    #expect(Self.sent(outputs).map(\.kind) == [.start])
  }

  @Test func aBoardMadeForAnotherRoundIsIgnored() {
    let (making, _) = Self.run(
      .closed, [.opened(Self.seat), .fetched(nil), .chose(.gentle, seed: Self.seed)])
    let other = SudokuPuzzle.make(seed: 99, level: .gentle)
    #expect(M.transition(making, .made(other)) == (making, []))
  }

  // MARK: Writing

  @Test func aTapPicksTheCellAndTellsThePartner() {
    let play = Self.playing()
    let (state, outputs) = M.transition(.playing(play), .tapped(Self.empty))
    guard case .playing(let after) = state else { return }
    #expect(after.selected == Self.empty)
    #expect(outputs == [.cursor(round: play.sync.round, .at(Self.empty))])
  }

  @Test(arguments: [-1, 81])
  func aTapOffTheBoardIsIgnored(cell: Int) {
    let play = Self.playing()
    #expect(M.transition(.playing(play), .tapped(cell)) == (.playing(play), []))
  }

  @Test func aDigitWithoutACellIsIgnored() {
    let play = Self.playing()
    #expect(M.transition(.playing(play), .digit(4)) == (.playing(play), []))
  }

  @Test func aGivenCannotBeWritten() {
    let (state, _) = Self.run(.playing(Self.playing()), [.tapped(Self.given)])
    #expect(M.transition(state, .digit(4)) == (state, []))
    #expect(M.transition(state, .erased) == (state, []))
  }

  @Test func aDigitIsSentAndTheSameDigitAgainTakesItOut() {
    let (written, first) = Self.run(.playing(Self.playing()), [.tapped(Self.empty), .digit(4)])
    #expect(Self.sent(first).map(\.args) == [[Self.empty, 4]])
    #expect(first.last == .felt(.tap))
    guard case .playing(let play) = written else { return }
    #expect(play.board.entries[Self.empty] == SudokuBoard.Entry(digit: 4, by: "me"))
    let (cleared, second) = M.transition(written, .digit(4))
    guard case .playing(let after) = cleared else { return }
    #expect(after.board.entries[Self.empty] == nil)
    // The first move is still on its way, so the second waits behind it.
    #expect(Self.sent(second).isEmpty)
    #expect(after.sync.log.pending.map(\.kind) == [.set, .clear])
  }

  @Test func theNextMoveGoesOnceTheRoomKeepsTheFirst() {
    let (state, first) = Self.run(
      .playing(Self.playing()), [.tapped(Self.empty), .digit(4)])
    let (waiting, _) = M.transition(state, .digit(5))
    guard case .playing(let play) = waiting, let move = Self.sent(first).first else { return }
    let start = play.sync.log.kept[0]
    let kept = PuzzleRound(
      game: .sudoku, id: play.sync.round,
      moves: [start, PuzzleMove(id: move.id, n: 2, by: "me", kind: .set, args: move.args)])
    let (_, outputs) = M.transition(waiting, .kept(kept))
    #expect(Self.sent(outputs).map(\.args) == [[Self.empty, 5]])
  }

  @Test func aFailedSendWaitsAndGoesWhenOnline() {
    let (state, _) = Self.run(.playing(Self.playing()), [.tapped(Self.empty), .digit(4)])
    let (failed, none) = M.transition(state, .sendFailed)
    #expect(none.isEmpty)
    guard case .playing(let play) = failed else { return }
    #expect(play.sync.unsent)
    let (_, outputs) = M.transition(failed, .online)
    #expect(Self.sent(outputs).map(\.args) == [[Self.empty, 4]])
  }

  @Test func pencilMarksGoOnAndOff() {
    let (marked, outputs) = Self.run(
      .playing(Self.playing()), [.tapped(Self.empty), .pencilToggled, .digit(2)])
    #expect(Self.sent(outputs).map(\.kind) == [.mark])
    guard case .playing(let play) = marked else { return }
    #expect(play.board.marks[Self.empty] == [2])
    let (unmarked, _) = M.transition(marked, .digit(2))
    guard case .playing(let after) = unmarked else { return }
    #expect(after.board.marks[Self.empty] == nil)
  }

  @Test func erasingAnEmptyCellIsIgnored() {
    let (state, _) = Self.run(.playing(Self.playing()), [.tapped(Self.empty)])
    #expect(M.transition(state, .erased) == (state, []))
  }

  @Test func aClashPuzzlesTheCatButIsKept() {
    let peer = SudokuGrid.peers[Self.empty].first { Self.puzzle.givens[$0] != 0 }!
    let digit = Self.puzzle.givens[peer]
    let (state, _) = Self.run(.playing(Self.playing()), [.tapped(Self.empty), .digit(digit)])
    guard case .playing(let play) = state else { return }
    #expect(play.cat == .puzzled)
    #expect(play.board.entries[Self.empty]?.digit == digit)
  }

  @Test func theCatFindsWrongDigitsOnlyWhenAsked() {
    let wrong = Self.puzzle.solution[Self.empty] % 9 + 1
    let (written, _) = Self.run(.playing(Self.playing()), [.tapped(Self.empty), .digit(wrong)])
    guard case .playing(let before) = written else { return }
    #expect(before.sniffed.isEmpty)
    let (asked, _) = M.transition(written, .askedCat)
    guard case .playing(let play) = asked else { return }
    #expect(play.cat == .sniffed(wrong: 1))
    #expect(play.sniffed == [Self.empty])
  }

  @Test func theLastRightDigitSolvesTheBoard() {
    let empties = (0..<81).filter { Self.puzzle.givens[$0] == 0 }
    var events: [M.Event] = []
    for cell in empties {
      events += [.tapped(cell), .digit(Self.puzzle.solution[cell])]
    }
    let (state, outputs) = Self.run(.playing(Self.playing()), events)
    guard case .solved(let play) = state else {
      Issue.record("not solved: \(state)")
      return
    }
    #expect(play.cat == .proud)
    #expect(outputs.last == .felt(.solved))
    #expect(M.transition(state, .digit(1)) == (state, []))
    #expect(M.transition(state, .tapped(0)) == (state, []))
  }

  // MARK: The first move

  @Test func theFirstMoveRingsACellOnlyItsRightDigitFits() throws {
    let play = Self.playing()
    guard case .cell(let cell) = play.coach else {
      Issue.record("no cell: \(String(describing: play.coach))")
      return
    }
    #expect(play.board.grid[cell] == 0)
    #expect(play.board.grid.candidates(cell) == 1 << Self.puzzle.solution[cell])
  }

  @Test func pickingTheRingedCellRingsItsDigitAndSettingItEndsTheCoaching() throws {
    guard case .cell(let cell) = Self.playing().coach else {
      Issue.record("no cell")
      return
    }
    let digit = Self.puzzle.solution[cell]
    let (picked, _) = M.transition(.playing(Self.playing()), .tapped(cell))
    let play = try #require(Self.play(picked))
    #expect(play.coach == .digit(digit))
    let (set, _) = M.transition(picked, .digit(digit))
    let after = try #require(Self.play(set))
    #expect(after.coach == nil)
    let (erased, _) = M.transition(set, .erased)
    let cleared = try #require(Self.play(erased))
    #expect(cleared.coach == nil)
  }

  @Test func thePartnersDigitLeavesYourFirstMoveToTeach() throws {
    let play = Self.playing()
    let cell = Self.empty
    let move = PuzzleMove(id: "t1", n: 2, by: "them", kind: .set, args: [cell, 1])
    let (state, _) = M.transition(.playing(play), .relayed(round: play.sync.round, move))
    let after = try #require(Self.play(state))
    #expect(after.coach != nil)
  }

  // MARK: The partner

  @Test func thePartnerArrivingIsGreeted() {
    let play = Self.playing()
    let (state, _) = M.transition(.playing(play), .cursor(round: play.sync.round, .here))
    guard case .playing(let after) = state else { return }
    #expect(after.cat == .greeting)
    #expect(after.partnerIsHere)
    let (left, _) = M.transition(state, .partnerLeft)
    guard case .playing(let gone) = left else { return }
    #expect(!gone.partnerIsHere)
  }

  @Test func aCursorOnAnotherRoundIsIgnored() {
    let play = Self.playing()
    #expect(
      M.transition(.playing(play), .cursor(round: "s-g-other", .here)) == (.playing(play), []))
  }

  @Test func aPartnersRelayedDigitIsDrawnInTheirName() {
    let play = Self.playing()
    let move = PuzzleMove(id: "t1", n: 2, by: "them", kind: .set, args: [Self.empty, 7])
    let (state, outputs) = M.transition(.playing(play), .relayed(round: play.sync.round, move))
    #expect(outputs.isEmpty)
    guard case .playing(let after) = state else { return }
    #expect(after.board.entries[Self.empty] == SudokuBoard.Entry(digit: 7, by: "them"))
  }

  @Test func aRelayedMoveAfterAGapFetches() {
    let play = Self.playing()
    let move = PuzzleMove(id: "t1", n: 5, by: "them", kind: .set, args: [Self.empty, 7])
    #expect(
      M.transition(.playing(play), .relayed(round: play.sync.round, move))
        == (.playing(play), [.fetch]))
  }

  @Test func thePartnerStartingANewBoardIsFollowed() {
    let id = SudokuPuzzle.roundID(seed: 8, level: .tricky)
    let start = PuzzleMove(id: "t1", n: 1, by: "them", kind: .start)
    let (state, outputs) = M.transition(.playing(Self.playing()), .relayed(round: id, start))
    guard case .making(let making) = state else {
      Issue.record("not making: \(state)")
      return
    }
    #expect(making.partner == .here)
    #expect(outputs == [.make(seed: 8, level: .tricky)])
  }

  @Test func aMidRoundMoveOfAnotherBoardFetches() {
    let move = PuzzleMove(id: "t1", n: 4, by: "them", kind: .set, args: [0, 1])
    let (state, outputs) = M.transition(.playing(Self.playing()), .relayed(round: "s-g-x", move))
    #expect(state == .loading(Self.seat))
    #expect(outputs == [.fetch])
  }

  // MARK: Leaving

  @Test func aNewBoardGoesBackToTheChoiceAndLetsThePartnerKnow() {
    let play = Self.playing()
    let (state, outputs) = M.transition(.playing(play), .newPuzzle)
    #expect(state == .choosing(M.Choosing(seat: Self.seat, last: nil, offline: false)))
    #expect(outputs == [.cursor(round: play.sync.round, .away)])
  }

  @Test func leavingClosesAndSaysAway() {
    let play = Self.playing()
    #expect(
      M.transition(.playing(play), .left) == (.closed, [.cursor(round: play.sync.round, .away)]))
  }
}
