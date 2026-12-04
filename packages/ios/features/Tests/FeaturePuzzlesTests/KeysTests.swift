import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

@Suite struct KeysLockTests {
  private static let seeds: [UInt64] = Array(1...60)

  @Test(arguments: KeysLevel.allCases)
  func everyLockOpensToExactlyItsCode(level: KeysLevel) {
    let space = KeysSpace(level: level)
    for seed in Self.seeds {
      let lock = KeysLock.make(seed: seed, level: level)
      #expect(space.allowed(by: lock.first + lock.second) == [lock.code])
    }
  }

  @Test(arguments: KeysLevel.allCases)
  func neitherHalfOpensItAlone(level: KeysLevel) {
    let space = KeysSpace(level: level)
    for seed in Self.seeds {
      let lock = KeysLock.make(seed: seed, level: level)
      #expect(space.allowed(by: lock.first).count >= KeysLock.fewestAlone)
      #expect(space.allowed(by: lock.second).count >= KeysLock.fewestAlone)
    }
  }

  @Test(arguments: KeysLevel.allCases)
  func halvesAreShortAndBothHaveClues(level: KeysLevel) {
    for seed in Self.seeds {
      let lock = KeysLock.make(seed: seed, level: level)
      #expect(!lock.first.isEmpty && !lock.second.isEmpty)
      #expect(lock.first.count <= KeysLock.mostPerHalf)
      #expect(lock.second.count <= KeysLock.mostPerHalf)
    }
  }

  @Test func theSameSeedMakesTheSameLock() {
    #expect(KeysLock.make(seed: 99, level: .steady) == KeysLock.make(seed: 99, level: .steady))
    #expect(KeysLock.make(seed: 99, level: .steady) != KeysLock.make(seed: 100, level: .steady))
  }

  /// Both phones must make the same lock on every build: a change to the maker breaks every
  /// open round, so it has to be on purpose.
  @Test func theMakerIsPinned() {
    let lock = KeysLock.make(seed: 0x5eed, level: .steady)
    #expect(lock.code == [4, 5, 5, 1])
    #expect(
      lock.first.map(\.sentence) == [
        "Dial 3 is a leaf or a heart.", "Dial 1 is not a star.", "Dials 2 and 3 match.",
        "Dial 4 is a moon or a leaf.",
      ])
    #expect(
      lock.second.map(\.sentence) == [
        "There is exactly one drop.", "Dial 2 is a drop or a heart.", "Dial 1 is a key or a drop.",
        "There is exactly one leaf.",
      ])
  }

  @Test func roundIdsGoThereAndBack() {
    let id = KeysLock.roundID(seed: 0xabc, level: .tricky)
    #expect(id == "k-t-0000000000000abc")
    let parsed = KeysLock.parse(roundID: id)
    #expect(parsed?.seed == 0xabc)
    #expect(parsed?.level == .tricky)
    #expect(KeysLock.parse(roundID: "w-0000000000000abc") == nil)
    #expect(KeysLock.parse(roundID: "k-x-0000000000000abc") == nil)
    #expect(KeysLock.parse(roundID: "k-g-abc") == nil)
  }

  @Test func cluesReadAsSentences() {
    #expect(KeysClue.isNot(dial: 1, symbol: 1).sentence == "Dial 2 is not a leaf.")
    #expect(KeysClue.isEither(dial: 0, a: 0, b: 2).sentence == "Dial 1 is a moon or a star.")
    #expect(KeysClue.count(symbol: 3, count: 0).sentence == "There is no key.")
    #expect(KeysClue.count(symbol: 4, count: 1).sentence == "There is exactly one drop.")
    #expect(KeysClue.count(symbol: 5, count: 2).sentence == "There are exactly 2 hearts.")
    #expect(KeysClue.same(0, 3).sentence == "Dials 1 and 4 match.")
    #expect(KeysClue.differ(1, 2).sentence == "Dials 2 and 3 are different.")
  }

  @Test func everyTruthHoldsForItsCode() {
    let code = [2, 2, 0, 5]
    for clue in KeysLock.truths(about: code, level: .steady) {
      #expect(clue.holds(code))
    }
  }
}

@Suite struct KeysBoardTests {
  private static let lock = KeysLock.make(seed: 7, level: .steady)

  private static func move(_ kind: PuzzleMove.Kind, _ args: [Int]) -> PuzzleMove {
    PuzzleMove(id: "m", by: "me", kind: kind, args: args)
  }

  @Test func setAndClearTurnDials() {
    var board = KeysBoard(lock: Self.lock)
    board.apply(Self.move(.set, [1, 3]))
    #expect(board.dials == [nil, 3, nil, nil])
    board.apply(Self.move(.clear, [1]))
    #expect(board.dials == [nil, nil, nil, nil])
  }

  @Test func movesOutsideTheLockChangeNothing() {
    var board = KeysBoard(lock: Self.lock)
    board.apply(Self.move(.set, [9, 1]))
    board.apply(Self.move(.set, [0, 6]))
    board.apply(Self.move(.set, [0]))
    board.apply(Self.move(.place, [0, 1, 1, 0]))
    #expect(board.dials == [nil, nil, nil, nil])
  }

  @Test func aDialTurnsRoundAndStartsAtTheFirst() {
    var board = KeysBoard(lock: Self.lock)
    #expect(board.next(after: 0) == 0)
    board.apply(Self.move(.set, [0, 5]))
    #expect(board.next(after: 0) == 0)
    board.apply(Self.move(.set, [0, 2]))
    #expect(board.next(after: 0) == 3)
  }

  @Test func blankDialsMakeNoClueTrue() {
    let board = KeysBoard(lock: Self.lock)
    #expect(board.happy(.first) == 0)
    #expect(board.happy(.second) == 0)
    #expect(!board.isOpen)
  }

  @Test func theCodeOpensIt() {
    let moves = Self.lock.code.enumerated().map { Self.move(.set, [$0.offset, $0.element]) }
    let board = KeysBoard(lock: Self.lock, moves: moves)
    #expect(board.isOpen)
    #expect(board.happy(.first) == Self.lock.first.count)
  }

  @Test func anotherFullCodeDoesNotOpenIt() {
    let wrong = Self.lock.code.map { ($0 + 1) % Self.lock.level.symbols }
    let moves = wrong.enumerated().map { Self.move(.set, [$0.offset, $0.element]) }
    #expect(!KeysBoard(lock: Self.lock, moves: moves).isOpen)
  }
}

@Suite struct KeysMachineTests {
  typealias M = KeysMachine

  private static let seed: UInt64 = 21
  private static let level = KeysLevel.gentle
  private static let lock = KeysLock.make(seed: seed, level: level)
  private static let apart = M.Seat(me: "me", salt: "salt", together: false)
  private static let together = M.Seat(me: "me", salt: "salt", together: true)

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

  /// A lock this phone began, so its half is `first`, its start kept by the room.
  private static func playing(_ seat: M.Seat = apart) -> M.State {
    let (began, outputs) = run(
      .closed, [.opened(seat), .fetched(nil), .began(seed: seed, level: level)])
    guard let start = sent(outputs).first else { return began }
    return M.transition(began, .kept(round([start]))).0
  }

  private static func round(_ moves: [PuzzleMove]) -> PuzzleRound {
    let numbered = moves.enumerated().map {
      PuzzleMove(
        id: $0.element.id, n: $0.offset + 1, by: $0.element.by, kind: $0.element.kind,
        args: $0.element.args)
    }
    return PuzzleRound(game: .keys, id: lock.roundID, moves: numbered)
  }

  private static func play(_ state: M.State) -> M.Play? {
    switch state {
    case .playing(let play), .open(let play): play
    case .closed, .loading, .intro: nil
    }
  }

  private static func sent(_ outputs: [M.Output]) -> [PuzzleMove] {
    outputs.compactMap { if case .send(_, let move) = $0 { move } else { nil } }
  }

  /// Turns each dial from blank to the code's symbol.
  private static var turnsToTheCode: [M.Event] {
    lock.code.enumerated().flatMap { dial, symbol in
      Array(repeating: M.Event.turned(dial), count: symbol + 1)
    }
  }

  // MARK: Opening

  @Test func onlyOpeningLeavesClosed() {
    #expect(M.transition(.closed, .turned(0)) == (.closed, []))
    #expect(M.transition(.closed, .opened(Self.apart)) == (.loading(Self.apart), [.fetch]))
  }

  @Test func loadingRejectsPlay() {
    let loading = M.State.loading(Self.apart)
    #expect(M.transition(loading, .turned(0)).0 == loading)
    #expect(M.transition(loading, .began(seed: 1, level: .gentle)).0 == loading)
    #expect(M.transition(loading, .left).0 == .closed)
  }

  @Test func noRoundOrNoServerShowsTheIntro() {
    let (empty, _) = Self.run(.closed, [.opened(Self.apart), .fetched(nil)])
    #expect(empty == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
    let (offline, _) = Self.run(.closed, [.opened(Self.apart), .fetchFailed])
    #expect(offline == .intro(M.Intro(seat: Self.apart, last: nil, offline: true)))
  }

  @Test func introRejectsTurns() {
    let intro = M.State.intro(M.Intro(seat: Self.apart, last: nil, offline: false))
    #expect(M.transition(intro, .turned(0)).0 == intro)
    #expect(M.transition(intro, .again).0 == intro)
  }

  @Test func beginningSendsTheStart() {
    let (state, outputs) = Self.run(
      .closed, [.opened(Self.apart), .fetched(nil), .began(seed: Self.seed, level: Self.level)])
    #expect(Self.play(state)?.lock == Self.lock)
    #expect(Self.sent(outputs).map(\.kind) == [.start])
    #expect(outputs.contains(.cursor(round: Self.lock.roundID, .here)))
  }

  @Test func aFetchedRoundIsAdopted() {
    let start = PuzzleMove(id: "s", by: "them", kind: .start)
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(Self.round([start]))])
    let play = Self.play(state)
    #expect(play?.lock == Self.lock)
    #expect(play?.half == .second)
    #expect(play?.clues == Self.lock.second)
    #expect(play?.theirs == .first)
  }

  @Test func aRoundOfAnotherShapeShowsTheIntro() {
    let other = PuzzleRound(
      game: .keys, id: "w-0000000000000011",
      moves: [PuzzleMove(id: "s", n: 1, by: "them", kind: .start)])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(other)])
    #expect(state == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
  }

  // MARK: Playing

  @Test func theStarterHoldsTheFirstHalf() {
    let play = Self.play(Self.playing())
    #expect(play?.half == .first)
    #expect(play?.clues == Self.lock.first)
  }

  @Test func togetherShowsBothHalves() {
    let play = Self.play(Self.playing(Self.together))
    #expect(play?.half == nil)
    #expect(play?.clues == Self.lock.first + Self.lock.second)
    #expect(play?.theirs == nil)
  }

  @Test func aTurnSetsTheNextSymbolAndSendsIt() {
    let (state, outputs) = M.transition(Self.playing(), .turned(1))
    #expect(Self.play(state)?.board.dials[1] == 0)
    #expect(Self.sent(outputs).map(\.args) == [[1, 0]])
    #expect(outputs.contains(.felt(.turned)))
  }

  @Test func turnsOutsideTheLockAreRejected() {
    let start = Self.playing()
    #expect(M.transition(start, .turned(9)) == (start, []))
    #expect(M.transition(start, .cleared(-1)) == (start, []))
  }

  @Test func clearingABlankDialIsRejected() {
    let start = Self.playing()
    #expect(M.transition(start, .cleared(0)) == (start, []))
    let (turned, _) = M.transition(start, .turned(0))
    let (cleared, outputs) = M.transition(turned, .cleared(0))
    #expect(Self.play(cleared)?.board.dials[0] == nil)
    #expect(Self.sent(outputs).isEmpty, "the turn's move is still on its way")
    #expect(Self.play(cleared)?.sync.log.pending.last?.kind == .clear)
  }

  @Test func theCodeOpensTheLock() {
    let (state, outputs) = Self.run(Self.playing(Self.together), Self.turnsToTheCode)
    guard case .open = state else {
      Issue.record("expected open, got \(state)")
      return
    }
    #expect(outputs.contains(.felt(.opened)))
  }

  @Test func playingRejectsBeginAndAgain() {
    let start = Self.playing()
    #expect(M.transition(start, .began(seed: 5, level: .tricky)).0 == start)
    #expect(M.transition(start, .again).0 == start)
    #expect(M.transition(start, .opened(Self.apart)).0 == start)
  }

  @Test func thePartnersTurnArrivesLive() {
    let move = PuzzleMove(id: "p", n: 2, by: "them", kind: .set, args: [2, 4])
    let (state, outputs) = M.transition(
      Self.playing(), .relayed(round: Self.lock.roundID, move))
    #expect(Self.play(state)?.board.dials[2] == 4)
    #expect(outputs.isEmpty)
  }

  @Test func aMissedMoveFetchesTheRound() {
    let move = PuzzleMove(id: "p", n: 5, by: "them", kind: .set, args: [2, 4])
    let (_, outputs) = M.transition(Self.playing(), .relayed(round: Self.lock.roundID, move))
    #expect(outputs == [.fetch])
  }

  @Test func aNewRoundFromThePartnerReplacesThisOne() {
    let other = KeysLock.make(seed: 77, level: .tricky)
    let start = PuzzleMove(id: "s2", n: 1, by: "them", kind: .start)
    let (state, _) = M.transition(Self.playing(), .relayed(round: other.roundID, start))
    #expect(Self.play(state)?.lock == other)
    #expect(Self.play(state)?.half == .second)
  }

  @Test func aFailedSendWaitsAndGoesWhenOnline() {
    let (turned, first) = M.transition(Self.playing(), .turned(0))
    let move = Self.sent(first).first
    let (failed, _) = M.transition(turned, .sendFailed)
    #expect(Self.play(failed)?.sync.unsent == true)
    let (_, again) = M.transition(failed, .online)
    #expect(Self.sent(again).first == move)
  }

  @Test func thePartnersCursorIsKeptForThisRoundOnly() {
    let (here, _) = M.transition(Self.playing(), .cursor(round: Self.lock.roundID, .here))
    #expect(Self.play(here)?.partnerIsHere == true)
    let (other, _) = M.transition(Self.playing(), .cursor(round: "k-g-0000000000000001", .here))
    #expect(Self.play(other)?.partnerIsHere == false)
    let (gone, _) = M.transition(here, .partnerLeft)
    #expect(Self.play(gone)?.partnerIsHere == false)
  }

  @Test func leavingSaysAway() {
    let (state, outputs) = M.transition(Self.playing(), .left)
    #expect(state == .closed)
    #expect(outputs == [.cursor(round: Self.lock.roundID, .away)])
  }

  // MARK: Open

  @Test func anOpenLockRejectsTurns() {
    let (open, _) = Self.run(Self.playing(Self.together), Self.turnsToTheCode)
    #expect(M.transition(open, .turned(0)).0 == open)
    #expect(M.transition(open, .cleared(0)).0 == open)
    #expect(M.transition(open, .began(seed: 1, level: .gentle)).0 == open)
  }

  @Test func againShowsTheIntroWithTheOpenedLock() {
    let (open, _) = Self.run(Self.playing(Self.together), Self.turnsToTheCode)
    let (intro, outputs) = M.transition(open, .again)
    guard case .intro(let shown) = intro else {
      Issue.record("expected the intro, got \(intro)")
      return
    }
    #expect(shown.last?.isOpen == true)
    #expect(outputs == [.cursor(round: Self.lock.roundID, .away)])
  }
}
