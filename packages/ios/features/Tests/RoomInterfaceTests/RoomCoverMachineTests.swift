import RoomInterface
import Testing

struct RoomCoverMachineTests {
  typealias M = RoomCoverMachine

  @Test(arguments: [true, false])
  func launchStartsCovered(pictured: Bool) {
    #expect(M.launch(pictured: pictured) == .away(pictured ? .picture : .backdrop, wait: 0))
  }

  @Test(arguments: [true, false])
  func leavingALiveRoomKeepsWhatStandsIn(pictured: Bool) {
    #expect(
      M.transition(.live(wait: 3), .left(pictured: pictured)) == (
        .away(pictured ? .picture : .backdrop, wait: 3), []
      ))
  }

  @Test(arguments: [M.Stand.picture, .backdrop])
  func comingBackWaitsUnderTheStand(stand: M.Stand) {
    #expect(M.transition(.away(stand, wait: 3), .shown) == (.waiting(stand, wait: 4), [.wait(4)]))
  }

  @Test(arguments: [M.Stand.picture, .backdrop])
  func aDrawnRoomLiftsTheCover(stand: M.Stand) {
    #expect(M.transition(.waiting(stand, wait: 4), .drew) == (.lifting(stand, wait: 4), [.lift(4)]))
  }

  @Test func theLongestWaitLiftsItToo() {
    #expect(
      M.transition(.waiting(.picture, wait: 4), .waited(4)) == (
        .lifting(.picture, wait: 4), [.lift(4)]
      ))
  }

  @Test func theFadeEndsLive() {
    #expect(M.transition(.lifting(.picture, wait: 4), .faded(4)) == (.live(wait: 4), []))
  }

  @Test func aWholeTripLandsLive() {
    var state = M.launch(pictured: true)
    for event in [M.Event.shown, .drew, .faded(1), .left(pictured: true), .shown, .drew, .faded(2)]
    {
      state = M.transition(state, event).0
    }
    #expect(state == .live(wait: 2))
  }

  @Test(arguments: [
    M.State.away(.backdrop, wait: 2), .waiting(.backdrop, wait: 2), .lifting(.backdrop, wait: 2),
  ])
  func leavingAgainTakesANewPicture(state: M.State) {
    #expect(M.transition(state, .left(pictured: true)) == (.away(.picture, wait: 2), []))
  }

  @Test(arguments: [
    M.State.away(.picture, wait: 2), .waiting(.picture, wait: 2), .lifting(.picture, wait: 2),
  ])
  func leavingWithoutAPictureKeepsTheOneThere(state: M.State) {
    #expect(M.transition(state, .left(pictured: false)) == (.away(.picture, wait: 2), []))
  }

  @Test(arguments: [M.Stand.picture, .backdrop])
  func aPictureOfAnotherPlaceGivesWayToTheBackdrop(stand: M.Stand) {
    #expect(
      M.transition(.away(stand, wait: 2), .pictureElsewhere) == (.away(.backdrop, wait: 2), []))
  }

  @Test func aWaitAReturnReplacedChangesNothing() {
    #expect(
      M.transition(.waiting(.picture, wait: 5), .waited(4)) == (.waiting(.picture, wait: 5), []))
  }

  @Test func aFadeALaterCoverReplacedChangesNothing() {
    #expect(
      M.transition(.lifting(.picture, wait: 5), .faded(4)) == (.lifting(.picture, wait: 5), []))
  }

  @Test(arguments: [
    (M.State.live(wait: 1), M.Event.shown), (.live(wait: 1), .drew), (.live(wait: 1), .waited(1)),
    (.live(wait: 1), .faded(1)),
    (.away(.picture, wait: 1), .drew), (.away(.picture, wait: 1), .waited(1)),
    (.away(.picture, wait: 1), .faded(1)),
    (.waiting(.picture, wait: 1), .shown), (.waiting(.picture, wait: 1), .faded(1)),
    (.lifting(.picture, wait: 1), .shown), (.lifting(.picture, wait: 1), .drew),
    (.lifting(.picture, wait: 1), .waited(1)),
    (.live(wait: 1), .pictureElsewhere), (.waiting(.picture, wait: 1), .pictureElsewhere),
    (.lifting(.picture, wait: 1), .pictureElsewhere),
  ])
  func rejected(state: M.State, event: M.Event) {
    #expect(M.transition(state, event) == (state, []))
  }

  @Test func onlyTheLiveRoomHasNothingOverIt() {
    #expect(M.State.live(wait: 0).stand == nil)
    #expect(M.State.away(.backdrop, wait: 0).stand == .backdrop)
    #expect(M.State.lifting(.picture, wait: 0).isLifting)
    #expect(!M.State.away(.picture, wait: 0).isOnScreen)
    #expect(M.State.waiting(.picture, wait: 0).isOnScreen)
  }
}
