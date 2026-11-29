import Testing

@testable import PuzzlesInterface

private func kept(_ id: String, _ n: Int, by: String = "me") -> PuzzleMove {
  PuzzleMove(id: id, n: n, by: by, kind: .set, args: [0, 1])
}

@Suite struct PuzzleLogTests {
  @Test func aRelayedMoveInOrderIsKeptAndDropsItsPendingCopy() {
    var log = PuzzleLog(game: .sudoku, round: "r")
    log.add(PuzzleMove(id: "a", by: "me", kind: .set, args: [0, 1]))
    let taken = log.received(kept("a", 1))
    #expect(taken)
    #expect(log.kept.map(\.id) == ["a"])
    #expect(log.pending.isEmpty)
  }

  @Test func aMoveThatSkipsANumberIsRefusedAndChangesNothing() {
    var log = PuzzleLog(game: .sudoku, round: "r", kept: [kept("a", 1)])
    let taken = log.received(kept("c", 3))
    #expect(!taken)
    #expect(log.kept.count == 1)
  }

  @Test func aMoveAlreadyKeptIsNotKeptTwice() {
    var log = PuzzleLog(game: .sudoku, round: "r", kept: [kept("a", 1)])
    let taken = log.received(kept("a", 1))
    #expect(taken)
    #expect(log.kept.count == 1)
  }

  @Test func theRoomsViewOfTheSameRoundKeepsOnlyWhatItHasNotStored() {
    var log = PuzzleLog(game: .sudoku, round: "r")
    log.add(PuzzleMove(id: "a", by: "me", kind: .set))
    log.add(PuzzleMove(id: "b", by: "me", kind: .set))
    let adoption = log.adopt(PuzzleRound(game: .sudoku, id: "r", moves: [kept("a", 1)]))
    #expect(adoption == .updated)
    #expect(log.pending.map(\.id) == ["b"])
  }

  @Test func theSameIdFromThePartnerIsAnotherMove() {
    var log = PuzzleLog(game: .sudoku, round: "r")
    log.add(PuzzleMove(id: "a", by: "me", kind: .set))
    log.adopt(PuzzleRound(game: .sudoku, id: "r", moves: [kept("a", 1, by: "them")]))
    #expect(log.pending.map(\.id) == ["a"])
  }

  @Test func anotherRoundReplacesTheLogAndItsPendingMoves() {
    var log = PuzzleLog(game: .sudoku, round: "old")
    log.add(PuzzleMove(id: "a", by: "me", kind: .set))
    let adoption = log.adopt(PuzzleRound(game: .sudoku, id: "new", moves: [kept("z", 1)]))
    #expect(adoption == .replaced)
    #expect(log.round == "new")
    #expect(log.pending.isEmpty)
  }

  @Test func theStarterIsWhoeverOpenedTheRound() {
    let start = PuzzleMove(id: "s", n: 1, by: "them", kind: .start)
    #expect(PuzzleLog(PuzzleRound(game: .shelf, id: "r", moves: [start])).starter == "them")
  }
}

@Suite struct PuzzleSyncTests {
  private func sync() -> PuzzleSync {
    PuzzleSync(log: PuzzleLog(game: .sudoku, round: "s-g-00000000deadbeef"), me: "me", salt: "ab")
  }

  @Test func movesGoOneAtATimeInTheOrderTheyWereMade() {
    var sync = sync()
    let (first, sendFirst) = sync.make(.set, [0, 1])
    let (_, sendSecond) = sync.make(.set, [0, 2])
    #expect(sendFirst == first)
    #expect(sendSecond == nil)
    let (_, next) = sync.kept(
      PuzzleRound(
        game: .sudoku, id: sync.round, moves: [PuzzleMove(id: first.id, n: 1, by: "me", kind: .set)]
      ))
    #expect(next?.args == [0, 2])
  }

  @Test func idsAreUniqueInASittingAndCarryTheSaltAndRound() {
    var sync = sync()
    let (a, _) = sync.make(.set)
    let (b, _) = sync.make(.set)
    #expect(a.id == "ab-deadbeef-1")
    #expect(b.id == "ab-deadbeef-2")
  }

  @Test func aFailedSendWaitsAndGoesAgainWhenOnline() {
    var sync = sync()
    let (move, _) = sync.make(.set)
    sync.failed()
    #expect(sync.unsent)
    let again = sync.online()
    let twice = sync.online()
    #expect(again == move)
    #expect(twice == nil)
  }

  @Test func unsentClearsOnceTheRoomHasEverything() {
    var sync = sync()
    let (move, _) = sync.make(.set)
    sync.failed()
    _ = sync.kept(
      PuzzleRound(
        game: .sudoku, id: sync.round, moves: [PuzzleMove(id: move.id, n: 1, by: "me", kind: .set)])
    )
    #expect(!sync.unsent)
  }
}

@Suite struct PuzzleCursorTests {
  @Test(arguments: [(-1, PuzzleCursor.away), (999, .here), (40, .at(40)), (0, .at(0))])
  func theWireNumberMeansAPlace(wire: Int, cursor: PuzzleCursor) {
    #expect(PuzzleCursor(wire: wire) == cursor)
    #expect(cursor.wire == wire)
  }
}
