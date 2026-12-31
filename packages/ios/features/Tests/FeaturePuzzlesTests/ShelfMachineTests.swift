import PuzzlesInterface
import Testing

@testable import FeaturePuzzles

@Suite struct ShelfMachineTests {
  typealias M = ShelfMachine

  private static let seed: UInt64 = 17
  private static let level = ShelfLevel.make(seed: seed)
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

  /// A shelf this phone began, so its hand is `first`, its start kept by the room.
  private static func playing(_ seat: M.Seat = apart) -> M.State {
    let (began, outputs) = run(.closed, [.opened(seat), .fetched(nil), .began(seed: seed)])
    guard let start = sent(outputs).first else { return began }
    let kept = PuzzleRound(
      game: .shelf, id: level.roundID,
      moves: [PuzzleMove(id: start.id, n: 1, by: start.by, kind: .start)])
    return M.transition(began, .kept(kept)).0
  }

  private static func play(_ state: M.State) -> M.Play? {
    switch state {
    case .playing(let play), .done(let play): play
    case .closed, .loading, .intro: nil
    }
  }

  private static func sent(_ outputs: [M.Output]) -> [PuzzleMove] {
    outputs.compactMap { if case .send(_, let move) = $0 { move } else { nil } }
  }

  private static var mine: ShelfPiece { level.pieces.first { $0.owner == .first }! }
  private static var theirs: ShelfPiece { level.pieces.first { $0.owner == .second }! }

  /// Picks the piece, turns it upright and taps where the made solution has it.
  private static func placeAsSolved(_ piece: ShelfPiece) -> [M.Event] {
    let spot = level.solution[piece.id]!
    let upright = (4 - piece.handed % 4) % 4
    let first = piece.shape.cells[0]
    let tap = ShelfCell(x: spot.at.x + first.x, y: spot.at.y + first.y)
    return [.picked(piece.id)] + Array(repeating: .turned, count: upright) + [.tapped(tap)]
  }

  // MARK: Opening

  @Test func onlyOpeningLeavesClosed() {
    #expect(M.transition(.closed, .began(seed: 1)) == (.closed, []))
    #expect(M.transition(.closed, .opened(Self.apart)) == (.loading(Self.apart), [.fetch]))
  }

  @Test func aRoomWithNoShelfShowsTheIntro() {
    let (state, _) = Self.run(.closed, [.opened(Self.apart), .fetched(nil)])
    #expect(state == .intro(M.Intro(seat: Self.apart, last: nil, offline: false)))
    let (offline, _) = Self.run(.closed, [.opened(Self.apart), .fetchFailed])
    #expect(offline == .intro(M.Intro(seat: Self.apart, last: nil, offline: true)))
  }

  @Test(arguments: [M.Event.picked(1), .turned, .tapped(ShelfCell(x: 0, y: 0)), .askedCat, .again])
  func neitherLoadingNorTheIntroTakesPlay(event: M.Event) {
    #expect(M.transition(.loading(Self.apart), event) == (.loading(Self.apart), []))
    let intro = M.State.intro(M.Intro(seat: Self.apart, last: nil, offline: false))
    #expect(M.transition(intro, event) == (intro, []))
  }

  @Test func beginningSendsTheStartAndSaysHere() {
    let (state, outputs) = Self.run(
      .closed, [.opened(Self.apart), .fetched(nil), .began(seed: Self.seed)])
    let play = Self.play(state)
    #expect(play?.level == Self.level)
    #expect(play?.hand == .first)
    #expect(Self.sent(outputs).map(\.kind) == [.start])
    #expect(outputs.last == .cursor(round: Self.level.roundID, .here))
  }

  @Test func thePartnersShelfIsOpenedWithTheOtherHand() {
    let start = PuzzleMove(id: "t1", n: 1, by: "them", kind: .start)
    let round = PuzzleRound(game: .shelf, id: Self.level.roundID, moves: [start])
    let (state, outputs) = Self.run(.closed, [.opened(Self.apart), .fetched(round)])
    #expect(Self.play(state)?.hand == .second)
    #expect(outputs == [.cursor(round: Self.level.roundID, .here)])
  }

  // MARK: Hands

  @Test func onlyYourOwnThingsCanBePicked() {
    let state = Self.playing()
    #expect(M.transition(state, .picked(Self.theirs.id)) == (state, []))
    #expect(M.transition(state, .picked(999)) == (state, []))
    let (held, outputs) = M.transition(state, .picked(Self.mine.id))
    #expect(Self.play(held)?.held?.id == Self.mine.id)
    #expect(outputs == [.cursor(round: Self.level.roundID, .at(Self.mine.id))])
  }

  @Test func pickingTheHeldThingAgainPutsItBack() {
    let (state, outputs) = Self.run(Self.playing(), [.picked(Self.mine.id), .picked(Self.mine.id)])
    #expect(Self.play(state)?.held == nil)
    #expect(outputs == [.cursor(round: Self.level.roundID, .here)])
  }

  @Test func onOnePhoneEitherHandCanBePicked() {
    let (state, _) = Self.run(Self.playing(Self.together), [.picked(Self.theirs.id)])
    #expect(Self.play(state)?.held?.id == Self.theirs.id)
  }

  @Test func turningWithNothingHeldIsIgnored() {
    let state = Self.playing()
    #expect(M.transition(state, .turned) == (state, []))
  }

  @Test func turningTurnsTheHeldThing() {
    let (state, _) = Self.run(Self.playing(), [.picked(Self.mine.id), .turned])
    #expect(Self.play(state)?.held?.turns == Self.mine.handed + 1)
  }

  // MARK: Putting and lifting

  @Test func theDoorIsRefusedWithItsReason() {
    let (state, outputs) = Self.run(
      Self.playing(), [.picked(Self.mine.id), .tapped(Self.level.door)])
    #expect(Self.play(state)?.refused == .blocksDoor)
    #expect(Self.play(state)?.held?.id == Self.mine.id)
    #expect(outputs == [.felt(.refused)])
  }

  @Test func aThingPutDownIsSentAndLeftHeldNoMore() {
    let (state, outputs) = Self.run(Self.playing(), Self.placeAsSolved(Self.mine))
    let play = Self.play(state)
    #expect(play?.board.placed[Self.mine.id] != nil)
    #expect(play?.held == nil)
    #expect(play?.cat == .pleased)
    #expect(outputs.last == .felt(.put))
  }

  @Test func tappingAThingOnTheShelfTakesItOffIntoItsOwnersHand() {
    let (placed, _) = Self.run(Self.playing(), Self.placeAsSolved(Self.mine))
    let spot = Self.level.solution[Self.mine.id]!
    let cell = Self.play(placed)!.board.cells(of: Self.mine, spot)[0]
    let (state, outputs) = M.transition(placed, .tapped(cell))
    let play = Self.play(state)
    #expect(play?.board.placed[Self.mine.id] == nil)
    #expect(play?.held?.id == Self.mine.id)
    #expect(outputs.contains(.felt(.lifted)))
  }

  @Test func tappingAnEmptySquareWithNothingHeldIsIgnored() {
    let state = Self.playing()
    let free = ShelfCell(x: Self.level.door.x, y: Self.level.door.y)
    #expect(M.transition(state, .tapped(free)) == (state, []))
    #expect(M.transition(state, .tapped(ShelfCell(x: -1, y: 0))) == (state, []))
  }

  @Test func packingEverythingWithAWayUpIsDone() {
    let events = Self.level.pieces.flatMap(Self.placeAsSolved)
    let (state, outputs) = Self.run(Self.playing(Self.together), events)
    guard case .done(let play) = state else {
      Issue.record("not done: \(state)")
      return
    }
    #expect(play.cat == .climbing)
    #expect(outputs.last == .felt(.done))
    #expect(M.transition(state, .tapped(Self.level.door)) == (state, []))
    #expect(M.transition(state, .picked(Self.mine.id)) == (state, []))
    let (next, _) = M.transition(state, .again)
    #expect(next == .intro(M.Intro(seat: Self.together, last: play.board, offline: false)))
  }

  @Test func askingTheCatPointsAtOneOfYours() {
    let (state, _) = Self.run(Self.playing(), [.askedCat])
    guard case .pointing(let id) = Self.play(state)?.cat else {
      Issue.record("not pointing")
      return
    }
    #expect(Self.level.piece(id)?.owner == .first)
  }

  @Test func askingTheCatHandsTheThingTurnedAsTheOutline() {
    let (state, outputs) = Self.run(Self.playing(), [.askedCat])
    let play = Self.play(state)
    guard case .pointing(let id) = play?.cat else {
      Issue.record("not pointing")
      return
    }
    #expect(play?.held == M.Held(id: id, turns: Self.level.solution[id]!.turns))
    #expect(outputs == [.cursor(round: Self.level.roundID, .at(id))])
  }

  /// Every square of the outline, tapped, lays the thing on the outline.
  @Test func aTapOnTheOutlineLaysTheThingThere() throws {
    let (asked, _) = Self.run(Self.playing(), [.picked(Self.mine.id), .askedCat])
    let spot = try #require(Self.level.solution[Self.mine.id])
    let board = try #require(Self.play(asked)?.board)
    for cell in board.cells(of: Self.mine, spot) {
      let (state, _) = M.transition(asked, .tapped(cell))
      #expect(Self.play(state)?.board.placed[Self.mine.id] == spot)
    }
  }

  @Test func aThingTurnedAwayFromTheOutlineIsLaidUnderTheFinger() throws {
    let (asked, _) = Self.run(Self.playing(), [.picked(Self.mine.id), .askedCat])
    let spot = try #require(Self.level.solution[Self.mine.id])
    let cell = try #require(Self.play(asked)?.board.cells(of: Self.mine, spot).last)
    let turned = M.transition(asked, .turned).0
    let held = try #require(Self.play(turned)?.held)
    let expected = try #require(Self.play(turned)?.board)
      .placement(of: Self.mine, turns: held.turns, tapped: cell)
    let (state, _) = M.transition(turned, .tapped(cell))
    #expect(Self.play(state)?.board.placed[Self.mine.id] == (expected.1 == nil ? expected.0 : nil))
  }

  // MARK: The first move

  @Test func theFirstMoveStartsByPickingOneOfYours() throws {
    let play = try #require(Self.play(Self.playing()))
    guard case .pick(let id) = play.coach else {
      Issue.record("no pick: \(String(describing: play.coach))")
      return
    }
    #expect(Self.level.piece(id)?.owner == .first)
    #expect(play.outline == nil)
  }

  /// Held, the coach asks for a turn until the thing lies as its outline, then for the tap.
  @Test func aHeldThingIsTurnedToItsOutlineThenPlaced() throws {
    let piece = Self.mine
    let spot = try #require(Self.level.solution[piece.id])
    var (state, _) = Self.run(Self.playing(), [.picked(piece.id)])
    for _ in 0..<4 {
      let play = try #require(Self.play(state))
      let held = try #require(play.held)
      let matches = piece.shape.turned(held.turns) == piece.shape.turned(spot.turns)
      #expect(play.coach == (matches ? .place(piece: piece.id) : .turn(piece: piece.id)))
      #expect(play.outline == piece.id)
      state = M.transition(state, .turned).0
    }
  }

  @Test func theFirstThingPutDownEndsTheCoachingForGood() throws {
    let (placed, _) = Self.run(Self.playing(), Self.placeAsSolved(Self.mine))
    #expect(Self.play(placed)?.coach == nil)
    let spot = try #require(Self.level.solution[Self.mine.id])
    let cell = try #require(Self.play(placed)?.board.cells(of: Self.mine, spot).first)
    let (lifted, _) = M.transition(placed, .tapped(cell))
    #expect(Self.play(lifted)?.board.placed[Self.mine.id] == nil)
    #expect(Self.play(lifted)?.coach == nil)
  }

  @Test func thePartnersFirstThingLeavesYoursStillToTeach() throws {
    let spot = try #require(Self.level.solution[Self.theirs.id])
    let move = PuzzleMove(
      id: "t1", n: 2, by: "them", kind: .place,
      args: [Self.theirs.id, spot.at.x, spot.at.y, spot.turns])
    let (state, _) = M.transition(Self.playing(), .relayed(round: Self.level.roundID, move))
    #expect(Self.play(state)?.board.placed[Self.theirs.id] == spot)
    guard case .pick = Self.play(state)?.coach else {
      Issue.record("coaching ended by the partner's move")
      return
    }
  }

  // MARK: The partner

  @Test func thePartnersThingArrivesAndATakenHeldThingIsLetGo() {
    let state = Self.playing(Self.together)
    let (held, _) = M.transition(state, .picked(Self.theirs.id))
    let spot = Self.level.solution[Self.theirs.id]!
    let move = PuzzleMove(
      id: "t1", n: 2, by: "them", kind: .place,
      args: [Self.theirs.id, spot.at.x, spot.at.y, spot.turns])
    let (after, outputs) = M.transition(held, .relayed(round: Self.level.roundID, move))
    #expect(outputs.isEmpty)
    #expect(Self.play(after)?.board.placed[Self.theirs.id] == spot)
    #expect(Self.play(after)?.held == nil)
  }

  @Test func aRelayedMoveAfterAGapFetches() {
    let state = Self.playing()
    let move = PuzzleMove(id: "t1", n: 9, by: "them", kind: .lift, args: [1])
    #expect(M.transition(state, .relayed(round: Self.level.roundID, move)) == (state, [.fetch]))
  }

  @Test func thePartnerStartingAnotherShelfIsFollowed() {
    let other = ShelfLevel.roundID(seed: 99)
    let start = PuzzleMove(id: "t1", n: 1, by: "them", kind: .start)
    let (state, _) = M.transition(Self.playing(), .relayed(round: other, start))
    #expect(Self.play(state)?.level.seed == 99)
    #expect(Self.play(state)?.partnerIsHere == true)
    #expect(Self.play(state)?.hand == .second)
  }

  @Test func thePartnerArrivingIsGreetedAndLeavingIsSeen() {
    let (state, _) = Self.run(
      Self.playing(), [.cursor(round: Self.level.roundID, .at(Self.theirs.id))])
    #expect(Self.play(state)?.cat == .greeting)
    #expect(Self.play(state)?.partnerHolds == Self.theirs.id)
    let (left, _) = M.transition(state, .partnerLeft)
    #expect(Self.play(left)?.partnerIsHere == false)
  }

  @Test func aFailedSendWaitsAndGoesWhenOnline() {
    let (began, _) = Self.run(.closed, [.opened(Self.apart), .fetched(nil)])
    let (state, _) = Self.run(began, [.began(seed: Self.seed), .sendFailed])
    #expect(Self.play(state)?.sync.unsent == true)
    let (_, outputs) = M.transition(state, .online)
    #expect(Self.sent(outputs).map(\.kind) == [.start])
  }

  @Test func leavingClosesAndSaysAway() {
    #expect(
      M.transition(Self.playing(), .left)
        == (.closed, [.cursor(round: Self.level.roundID, .away)]))
  }
}
