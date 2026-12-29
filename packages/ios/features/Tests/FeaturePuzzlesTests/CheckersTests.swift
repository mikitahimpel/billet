import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

/// Squares are `row * 8 + column` from the top left; dark starts on rows 5 to 7.
private func square(_ row: Int, _ column: Int) -> Int { row * CheckersBoard.size + column }

private func board(
  _ pieces: [Int: CheckersPiece], turn: CheckersSide = .dark
) -> CheckersBoard {
  var squares = [CheckersPiece?](repeating: nil, count: 64)
  for (at, piece) in pieces { squares[at] = piece }
  return CheckersBoard(squares: squares, turn: turn)
}

private let darkMan = CheckersPiece(side: .dark)
private let lightMan = CheckersPiece(side: .light)
private let darkKing = CheckersPiece(side: .dark, king: true)
private let lightKing = CheckersPiece(side: .light, king: true)

@Suite struct CheckersBoardTests {
  @Test func theOpeningHasTwelveMenEachOnDarkSquaresAndDarkMovesFirst() {
    let opening = CheckersBoard.opening
    #expect(opening.pieces(of: .dark) == 12)
    #expect(opening.pieces(of: .light) == 12)
    #expect(opening.turn == .dark)
    for at in opening.squares.indices where opening.squares[at] != nil {
      #expect(CheckersBoard.isDark(at))
    }
    #expect(opening.squares[square(7, 0)] == darkMan)
    #expect(opening.squares[square(0, 1)] == lightMan)
  }

  @Test func darkHasSevenOpeningSteps() {
    let steps = Set(CheckersBoard.opening.steps())
    let expected: Set<CheckersStep> = [
      .init(from: 40, to: 33), .init(from: 42, to: 33), .init(from: 42, to: 35),
      .init(from: 44, to: 35), .init(from: 44, to: 37), .init(from: 46, to: 37),
      .init(from: 46, to: 39),
    ]
    #expect(steps == expected)
  }

  @Test func aStepHandsTheTurnOver() {
    var opening = CheckersBoard.opening
    let played1 = opening.play(CheckersStep(from: 42, to: 35))
    #expect(played1)
    #expect(opening.turn == .light)
    #expect(opening.lastTurn == [CheckersStep(from: 42, to: 35)])
  }

  @Test func anIllegalStepChangesNothing() {
    var opening = CheckersBoard.opening
    let before = opening
    let refused2 = opening.play(CheckersStep(from: 42, to: 34))
    #expect(!refused2)
    let refused3 = opening.play(CheckersStep(from: 17, to: 24))
    #expect(!refused3)
    let refused4 = opening.play(CheckersStep(from: 42, to: 28))
    #expect(!refused4)
    #expect(opening == before)
  }

  @Test func aCaptureIsCompulsory() {
    let position = board([
      square(5, 4): darkMan, square(5, 0): darkMan, square(4, 3): lightMan, square(0, 1): lightMan,
    ])
    #expect(position.steps() == [CheckersStep(from: square(5, 4), to: square(3, 2))])
    #expect(position.mustCapture)
    #expect(position.steps(from: square(5, 0)).isEmpty)
  }

  @Test func aJumpTakesThePieceJumpedOver() {
    var position = board([square(5, 4): darkMan, square(4, 3): lightMan, square(0, 1): lightMan])
    let played5 = position.play(CheckersStep(from: square(5, 4), to: square(3, 2)))
    #expect(played5)
    #expect(position.squares[square(4, 3)] == nil)
    #expect(position.squares[square(3, 2)] == darkMan)
    #expect(position.pieces(of: .light) == 1)
  }

  @Test func aManNeverCapturesBackwards() {
    let position = board([square(3, 2): darkMan, square(4, 3): lightMan])
    #expect(!position.mustCapture)
    #expect(Set(position.steps().map(\.to)) == [square(2, 1), square(2, 3)])
  }

  @Test func aKingStepsAndCapturesBothWays() {
    let free = board([square(3, 2): darkKing, square(0, 7): lightMan])
    #expect(
      Set(free.steps().map(\.to)) == [square(2, 1), square(2, 3), square(4, 1), square(4, 3)])
    let behind = board([square(3, 2): darkKing, square(4, 3): lightMan])
    #expect(behind.steps() == [CheckersStep(from: square(3, 2), to: square(5, 4))])
  }

  @Test func aKingDoesNotFly() {
    let position = board([square(7, 0): darkKing, square(0, 7): lightMan])
    #expect(Set(position.steps().map(\.to)) == [square(6, 1)])
  }

  @Test func aCaptureGoesOnWithTheSamePieceWhileItCan() {
    var position = board([
      square(5, 4): darkMan, square(4, 3): lightMan, square(2, 3): lightMan,
      square(0, 7): lightMan, square(7, 0): darkMan,
    ])
    let played6 = position.play(CheckersStep(from: square(5, 4), to: square(3, 2)))
    #expect(played6)
    #expect(position.turn == .dark)
    #expect(position.chain == square(3, 2))
    #expect(position.steps() == [CheckersStep(from: square(3, 2), to: square(1, 4))])
    let refused7 = position.play(CheckersStep(from: square(7, 0), to: square(6, 1)))
    #expect(!refused7)
    let played8 = position.play(CheckersStep(from: square(3, 2), to: square(1, 4)))
    #expect(played8)
    #expect(position.turn == .light)
    #expect(position.chain == nil)
    #expect(position.lastTurn.count == 2)
  }

  @Test func anyCaptureMayBeChosenNotOnlyTheLongest() {
    let position = board([
      square(5, 4): darkMan, square(4, 3): lightMan, square(2, 3): lightMan,
      square(5, 0): darkMan, square(4, 1): lightMan, square(0, 7): lightMan,
    ])
    #expect(
      Set(position.steps())
        == [
          CheckersStep(from: square(5, 4), to: square(3, 2)),
          CheckersStep(from: square(5, 0), to: square(3, 2)),
        ])
  }

  @Test func reachingTheFarRowCrownsAndEndsTheTurn() {
    var position = board([
      square(2, 5): darkMan, square(1, 4): lightMan, square(1, 2): lightMan,
      square(7, 6): lightMan,
    ])
    let played9 = position.play(CheckersStep(from: square(2, 5), to: square(0, 3)))
    #expect(played9)
    #expect(position.squares[square(0, 3)] == darkKing)
    // As a king it could jump the man on (1, 2) now, but the crowning ended the turn.
    #expect(position.chain == nil)
    #expect(position.turn == .light)
  }

  @Test func takingTheLastPieceWins() {
    var position = board([square(5, 4): darkMan, square(4, 3): lightMan])
    position.play(CheckersStep(from: square(5, 4), to: square(3, 2)))
    #expect(position.outcome == .won(.dark))
    #expect(position.steps().isEmpty)
  }

  @Test func aSideWithNoStepLoses() {
    // Light's only man is stuck behind two dark men that guard the square past it.
    var position = board([
      square(1, 0): lightMan, square(2, 1): darkMan, square(3, 2): darkMan, square(7, 6): darkMan,
    ])
    let played10 = position.play(CheckersStep(from: square(7, 6), to: square(6, 5)))
    #expect(played10)
    #expect(position.outcome == .won(.dark))
  }

  @Test func fortyQuietTurnsEachIsADraw() {
    var position = board([square(0, 1): darkKing, square(7, 6): lightKing])
    let darkSteps = [CheckersStep(from: 1, to: 8), CheckersStep(from: 8, to: 1)]
    let lightSteps = [CheckersStep(from: 62, to: 53), CheckersStep(from: 53, to: 62)]
    for turn in 0..<(CheckersBoard.quietTurnsToDraw - 1) {
      let steps = turn.isMultiple(of: 2) ? darkSteps : lightSteps
      let played11 = position.play(steps[(turn / 2) % 2])
      #expect(played11)
    }
    #expect(position.outcome == nil)
    let played12 = position.play(lightSteps[1])
    #expect(played12)
    #expect(position.outcome == .drawn)
    #expect(position.steps().isEmpty)
  }

  @Test func aManMovingResetsTheQuietCount() {
    var position = board([square(0, 1): darkKing, square(5, 6): lightMan, square(7, 0): darkMan])
    position.play(CheckersStep(from: 1, to: 8))
    #expect(position.quietTurns == 1)
    position.play(CheckersStep(from: square(5, 6), to: square(6, 5)))
    #expect(position.quietTurns == 0)
  }
}

@Suite struct CheckersGameTests {
  private static let round = CheckersGame.roundID(seed: 0xab)

  private static func start(by member: String = "me", first: CheckersGame.First = .starter)
    -> PuzzleMove
  {
    PuzzleMove(id: "s", n: 1, by: member, kind: .start, args: [first.rawValue])
  }

  private static func step(_ n: Int, by member: String, _ from: Int, _ to: Int) -> PuzzleMove {
    PuzzleMove(id: "m\(n)", n: n, by: member, kind: .place, args: [from, to])
  }

  @Test func roundIdsAreNewForEverySeedAndKnownAgain() {
    #expect(Self.round == "c-00000000000000ab")
    #expect(CheckersGame.isRoundID(Self.round))
    #expect(!CheckersGame.isRoundID("k-g-00000000000000ab"))
    #expect(!CheckersGame.isRoundID("c-12"))
    #expect(!CheckersGame.isRoundID("c-zz000000000000ab"))
  }

  @Test func theStarterPlaysDarkUnlessTheyGaveItAway() {
    let mine = CheckersGame(round: Self.round, moves: [Self.start()], checksMover: true)
    #expect(mine.side(of: "me") == .dark)
    #expect(mine.side(of: "them") == .light)
    let given = CheckersGame(
      round: Self.round, moves: [Self.start(first: .partner)], checksMover: true)
    #expect(given.side(of: "me") == .light)
    #expect(given.side(of: "them") == .dark)
  }

  @Test func aStepOutOfTurnOrByTheWrongSideIsSkipped() {
    let moves = [
      Self.start(), Self.step(2, by: "them", 42, 35), Self.step(3, by: "me", 42, 35),
      Self.step(4, by: "me", 35, 28), Self.step(5, by: "them", 21, 28),
    ]
    let game = CheckersGame(round: Self.round, moves: moves, checksMover: true)
    #expect(game.board.squares[35] == darkMan)
    #expect(game.board.squares[28] == lightMan)
    #expect(game.board.turn == .dark)
  }

  @Test func onOnePhoneOneMemberPlaysBothSides() {
    let moves = [Self.start(), Self.step(2, by: "me", 42, 35), Self.step(3, by: "me", 21, 28)]
    let game = CheckersGame(round: Self.round, moves: moves, checksMover: false)
    #expect(game.board.squares[28] == lightMan)
    #expect(game.plays("me", .light))
  }

  @Test func onlyAStepThatEndsTheTurnHandsItOver() {
    var game = CheckersGame(round: Self.round, checksMover: true)
    let refused13 = game.apply(Self.start())
    #expect(!refused13)
    let played14 = game.apply(Self.step(2, by: "me", 42, 35))
    #expect(played14)
    var given = CheckersGame(round: Self.round, checksMover: true)
    let played15 = given.apply(Self.start(first: .partner))
    #expect(played15)
    var together = CheckersGame(round: Self.round, checksMover: false)
    together.apply(Self.start())
    let refused16 = together.apply(Self.step(2, by: "me", 42, 35))
    #expect(!refused16)
  }

  @Test func handsOverReplaysUpToTheMove() {
    let moves = [Self.start(), Self.step(2, by: "me", 42, 35), Self.step(3, by: "them", 21, 28)]
    #expect(
      CheckersGame.handsOver(moves[1], in: moves, round: Self.round, checksMover: true))
    #expect(
      !CheckersGame.handsOver(moves[0], in: moves, round: Self.round, checksMover: true))
    let unknown = PuzzleMove(id: "x", by: "me", kind: .place, args: [1, 2])
    #expect(
      !CheckersGame.handsOver(unknown, in: moves, round: Self.round, checksMover: true))
  }
}

@Suite struct CheckersMachineTests {
  typealias M = CheckersMachine

  private static let apart = M.Seat(me: "me", salt: "0000abcd", together: false)
  private static let together = M.Seat(me: "me", salt: "0000abcd", together: true)
  private static let seed: UInt64 = 0xab
  private static let round = CheckersGame.roundID(seed: seed)

  private static func run(_ state: M.State, _ events: [M.Event]) -> (M.State, [M.Output]) {
    events.reduce((state, [M.Output]())) { result, event in
      let (next, outputs) = M.transition(result.0, event)
      return (next, result.1 + outputs)
    }
  }

  /// The room's copy of moves: numbered from 1 in order.
  private static func kept(_ moves: [PuzzleMove]) -> PuzzleRound {
    let numbered = moves.enumerated().map {
      PuzzleMove(
        id: $0.element.id, n: $0.offset + 1, by: $0.element.by, kind: $0.element.kind,
        args: $0.element.args)
    }
    return PuzzleRound(game: .checkers, id: round, moves: numbered)
  }

  private static func play(_ state: M.State) -> M.Play? {
    switch state {
    case .playing(let play), .over(let play): play
    case .closed, .loading, .intro: nil
    }
  }

  private static func sent(_ outputs: [M.Output]) -> [(PuzzleMove, Bool)] {
    outputs.compactMap {
      if case .send(_, let move, let handsOver) = $0 { (move, handsOver) } else { nil }
    }
  }

  private static func started(_ seat: M.Seat = apart) -> (M.State, [M.Output]) {
    run(.closed, [.opened(seat), .fetched(nil), .began(seed: seed)])
  }

  // MARK: Opening

  @Test func onlyOpeningLeavesClosed() {
    #expect(M.transition(.closed, .tapped(42)) == (.closed, []))
    #expect(M.transition(.closed, .opened(Self.apart)) == (.loading(Self.apart), [.fetch]))
  }

  @Test(arguments: [
    M.Event.tapped(42), .began(seed: 1), .again, .online, .partnerLeft, .sendFailed,
  ])
  func loadingRejects(_ event: M.Event) {
    let loading = M.State.loading(Self.apart)
    #expect(M.transition(loading, event) == (loading, []))
  }

  @Test func noRoundOrNoServerShowsTheIntro() {
    let (empty, _) = Self.run(.closed, [.opened(Self.apart), .fetched(nil)])
    #expect(empty == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
    let (offline, _) = Self.run(.closed, [.opened(Self.apart), .fetchFailed])
    #expect(offline == .intro(M.Intro(seat: Self.apart, last: nil, offline: true)))
  }

  @Test(arguments: [
    M.Event.tapped(42), .again, .online,
    .kept(
      PuzzleRound(
        game: .checkers, id: "c-0000000000000001", moves: [])),
  ])
  func introRejects(_ event: M.Event) {
    let intro = M.State.intro(M.Intro(seat: Self.apart, last: nil, offline: false))
    #expect(M.transition(intro, event) == (intro, []))
  }

  @Test func beginningSendsTheStartWithDarkForThisPhone() {
    let (state, outputs) = Self.started()
    let sent = Self.sent(outputs)
    #expect(sent.map(\.0.kind) == [.start])
    #expect(sent.first?.0.args == [0])
    #expect(sent.first?.1 == false)
    #expect(outputs.contains(.cursor(round: Self.round, .here)))
    #expect(Self.play(state)?.mine == .dark)
    #expect(Self.play(state)?.isMyTurn == true)
  }

  @Test func aRoundOfAnotherShapeShowsTheIntro() {
    let other = PuzzleRound(
      game: .checkers, id: "k-g-0000000000000011",
      moves: [PuzzleMove(id: "s", n: 1, by: "them", kind: .start)])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(other)])
    #expect(state == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
  }

  @Test func aFetchedRoundStartedByThePartnerPutsThisPhoneOnLight() {
    let start = PuzzleMove(id: "s", by: "them", kind: .start, args: [0])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(Self.kept([start]))])
    let play = Self.play(state)
    #expect(play?.mine == .light)
    #expect(play?.isMyTurn == false)
  }

  // MARK: Taps

  @Test func pickingAPieceShowsWhereItMayGo() {
    let (state, outputs) = Self.run(Self.started().0, [.tapped(42)])
    #expect(Self.play(state)?.selected == 42)
    #expect(Set(Self.play(state)?.targets ?? []) == [33, 35])
    #expect(outputs == [.felt(.picked), .cursor(round: Self.round, .at(42))])
  }

  @Test func aPieceThatCannotMoveIsRefused() {
    let (state, outputs) = Self.run(Self.started().0, [.tapped(49)])
    #expect(Self.play(state)?.selected == nil)
    #expect(outputs == [.felt(.refused)])
  }

  @Test func tappingThePickedPieceAgainPutsItDown() {
    let (state, outputs) = Self.run(Self.started().0, [.tapped(42), .tapped(42)])
    #expect(Self.play(state)?.selected == nil)
    #expect(outputs.last == .cursor(round: Self.round, .here))
  }

  @Test func tappingAnEmptySquareLetsGo() {
    let (state, _) = Self.run(Self.started().0, [.tapped(42), .tapped(0)])
    #expect(Self.play(state)?.selected == nil)
  }

  @Test func steppingSendsThePlaceAndHandsTheTurnOver() {
    let (state, outputs) = Self.run(Self.started().0, [.tapped(42), .tapped(35)])
    let play = Self.play(state)
    #expect(play?.board.squares[35] == darkMan)
    #expect(play?.isMyTurn == false)
    #expect(outputs.contains(.felt(.moved)))
    // The start is still on its way, so the step waits behind it.
    #expect(Self.sent(outputs).isEmpty)
  }

  @Test func theWaitingStepGoesWhenTheStartIsKeptAndSaysItHandsOver() {
    let (playing, outputs) = Self.run(Self.started().0, [.tapped(42), .tapped(35)])
    let moves = Self.play(playing)?.sync.log.moves ?? []
    let (_, after) = M.transition(playing, .kept(Self.kept(Array(moves.prefix(1)))))
    let sent = Self.sent(after)
    #expect(Self.sent(outputs).isEmpty)
    #expect(sent.map(\.0.args) == [[42, 35]])
    #expect(sent.first?.1 == true)
  }

  @Test func aTapOnThePartnersTurnIsRefused() {
    let (playing, _) = Self.run(Self.started().0, [.tapped(42), .tapped(35)])
    let (state, outputs) = M.transition(playing, .tapped(21))
    #expect(state == playing)
    #expect(outputs == [.felt(.refused)])
  }

  @Test func aCaptureChainKeepsThePieceInHandAndDoesNotHandOver() {
    let start = Self.position(
      Self.apart,
      [
        square(5, 4): darkMan, square(4, 3): lightMan, square(2, 3): lightMan,
        square(0, 7): lightMan, square(7, 0): darkMan,
      ])
    let (jumped, outputs) = Self.run(start, [.tapped(square(5, 4)), .tapped(square(3, 2))])
    let play = Self.play(jumped)
    #expect(play?.board.chain == square(3, 2))
    #expect(play?.selected == square(3, 2))
    #expect(play?.isMyTurn == true)
    #expect(outputs.contains(.cursor(round: Self.round, .at(square(3, 2)))))
    let (other, refused) = M.transition(jumped, .tapped(square(7, 0)))
    #expect(other == jumped)
    #expect(refused == [.felt(.refused)])
    let (done, _) = M.transition(jumped, .tapped(square(1, 4)))
    #expect(Self.play(done)?.isMyTurn == false)
    #expect(Self.play(done)?.selected == nil)
  }

  // MARK: The first move

  @Test func theFirstMoveRingsAPieceThatCanMoveThenWhereItGoes() throws {
    let started = Self.started().0
    let play = try #require(Self.play(started))
    guard case .piece(let from) = play.coach else {
      Issue.record("no piece: \(String(describing: play.coach))")
      return
    }
    #expect(!play.board.steps(from: from).isEmpty)
    let picked = try #require(Self.play(M.transition(started, .tapped(from)).0))
    guard case .target(let to) = picked.coach else {
      Issue.record("no target: \(String(describing: picked.coach))")
      return
    }
    #expect(picked.targets.contains(to))
    let moved = try #require(Self.play(M.transition(.playing(picked), .tapped(to)).0))
    #expect(moved.coach == nil)
  }

  @Test func theFirstMoveIsTaughtOnlyOnThisPhonesTurn() {
    let start = PuzzleMove(id: "s", by: "them", kind: .start, args: [0])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(Self.kept([start]))])
    #expect(Self.play(state)?.coach == nil)
  }

  // MARK: The partner and the room

  @Test func aRelayedStepGivesThisPhoneTheMove() {
    let start = PuzzleMove(id: "s", by: "them", kind: .start, args: [0])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(Self.kept([start]))])
    let step = PuzzleMove(id: "a", n: 2, by: "them", kind: .place, args: [42, 35])
    let (after, outputs) = M.transition(state, .relayed(round: Self.round, step))
    #expect(Self.play(after)?.isMyTurn == true)
    #expect(outputs == [.felt(.yourTurn)])
  }

  @Test func aRelayedStepThatSkipsANumberFetches() {
    let start = PuzzleMove(id: "s", by: "them", kind: .start, args: [0])
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(Self.kept([start]))])
    let step = PuzzleMove(id: "a", n: 3, by: "them", kind: .place, args: [42, 35])
    let (after, outputs) = M.transition(state, .relayed(round: Self.round, step))
    #expect(after == state)
    #expect(outputs == [.fetch])
  }

  @Test func aNewGameStartedByThePartnerReplacesThisOne() {
    let (state, _) = Self.started()
    let other = CheckersGame.roundID(seed: 7)
    let start = PuzzleMove(id: "s2", n: 1, by: "them", kind: .start, args: [1])
    let (after, _) = M.transition(state, .relayed(round: other, start))
    #expect(Self.play(after)?.sync.round == other)
    #expect(Self.play(after)?.mine == .dark)
    #expect(Self.play(after)?.partnerIsHere == true)
  }

  @Test func aFailedSendWaitsAndGoesWhenOnline() {
    let (state, outputs) = Self.started()
    let (failed, _) = M.transition(state, .sendFailed)
    #expect(Self.play(failed)?.sync.unsent == true)
    let (_, again) = M.transition(failed, .online)
    #expect(Self.sent(again).map(\.0) == Self.sent(outputs).map(\.0))
  }

  @Test func theCursorFollowsOnlyThisRound() {
    let (state, _) = Self.started()
    let (here, _) = M.transition(state, .cursor(round: Self.round, .at(21)))
    #expect(Self.play(here)?.partnerSquare == 21)
    let (elsewhere, _) = M.transition(state, .cursor(round: "c-0000000000000009", .at(21)))
    #expect(Self.play(elsewhere)?.partnerSquare == nil)
    let (gone, _) = M.transition(here, .partnerLeft)
    #expect(Self.play(gone)?.partnerIsHere == false)
  }

  // MARK: The end

  /// A game this phone started as dark, set to a position; nothing has been sent yet.
  private static func position(_ seat: M.Seat, _ pieces: [Int: CheckersPiece]) -> M.State {
    let start = PuzzleMove(id: "s", by: seat.me, kind: .start, args: [0])
    let sync = PuzzleSync(log: PuzzleLog(kept([start])), me: seat.me, salt: seat.salt)
    var play = M.Play(seat: seat, sync: sync, partner: .away)
    play.game.board = board(pieces)
    return .playing(play)
  }

  /// One step from dark winning: light's last man on 26, dark to jump it from 35.
  private static func nearlyWon(_ seat: M.Seat) -> M.State {
    position(seat, [35: darkMan, 26: lightMan])
  }

  @Test func winningEndsTheGameWithSuccess() {
    let (over, outputs) = Self.run(Self.nearlyWon(Self.apart), [.tapped(35), .tapped(17)])
    guard case .over(let play) = over else {
      Issue.record("not over")
      return
    }
    #expect(play.board.outcome == .won(.dark))
    #expect(outputs.contains(.felt(.won)))
    #expect(Self.sent(outputs).last?.1 == true)
  }

  @Test(arguments: [M.Event.tapped(17), .began(seed: 3)])
  func overRejectsPlay(_ event: M.Event) {
    let (over, _) = Self.run(Self.nearlyWon(Self.apart), [.tapped(35), .tapped(17)])
    #expect(M.transition(over, event) == (over, []))
  }

  @Test func afterAGameTheOtherSideStartsTheNext() {
    let (over, _) = Self.run(Self.nearlyWon(Self.apart), [.tapped(35), .tapped(17)])
    let (intro, _) = M.transition(over, .again)
    guard case .intro(let next) = intro else {
      Issue.record("no intro")
      return
    }
    #expect(next.last != nil)
    #expect(!next.startsNext)
    let (begun, outputs) = M.transition(intro, .began(seed: 9))
    #expect(Self.sent(outputs).first?.0.args == [1])
    #expect(Self.sent(outputs).first?.1 == true)
    #expect(Self.play(begun)?.mine == .light)
  }

  @Test func onOnePhoneBothSidesMoveAndNothingIsHandedOver() {
    let (state, outputs) = Self.run(
      Self.started(Self.together).0, [.tapped(42), .tapped(35), .tapped(21), .tapped(28)])
    let play = Self.play(state)
    #expect(play?.board.squares[28] == lightMan)
    #expect(play?.isMyTurn == true)
    #expect(Self.sent(outputs).allSatisfy { !$0.1 })
  }

  @Test func leavingSaysThisPhoneIsAway() {
    let (state, _) = Self.started()
    #expect(M.transition(state, .left) == (.closed, [.cursor(round: Self.round, .away)]))
  }

  @Test func aNewGameMidGameGoesBackToTheStart() {
    let (state, _) = Self.started()
    let (intro, outputs) = M.transition(state, .again)
    #expect(intro == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
    #expect(outputs == [.cursor(round: Self.round, .away)])
  }
}
