import RoomInterface
import Testing

struct PlayPlaceMachineTests {
  typealias M = PlayPlaceMachine

  static let hid = M.News(key: "mischief.h1", line: "Sam hid the mouse for you")
  static let drew = M.News(key: "riddle.r1", line: "Sam drew you a riddle")

  static func context(
    seen: [String] = [], explained: Bool = true, news: [M.News] = [], looked: Set<String> = [],
    shown: Bool = false, wait: Int = 0
  ) -> M.Context {
    M.Context(
      memory: M.Memory(seen: seen, explained: explained), news: news, looked: looked, shown: shown,
      wait: wait)
  }

  @Test func startsCalmAndDark() {
    let state = M.initial(M.Memory(seen: ["x"], explained: true))
    #expect(state == .calm(Self.context(seen: ["x"])))
    #expect(state.light == .off)
    #expect(state.waiting == nil)
  }

  @Test func newsWhileTheRoomIsAwayWaitsFresh() {
    let (state, outputs) = M.transition(.calm(Self.context()), .news([Self.hid]))
    #expect(state == .fresh(Self.context(news: [Self.hid])))
    #expect(outputs.isEmpty)
    #expect(state.light == .quiet)
    #expect(state.waiting == Self.hid.line)
  }

  @Test func theFirstLookRaisesTheLightAndWaits() {
    let (state, outputs) = M.transition(.fresh(Self.context(news: [Self.hid])), .shown(true))
    #expect(
      state
        == .looking(Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 1)))
    #expect(outputs == [.wait(1)])
    #expect(state.light == .firstLook)
  }

  @Test func newsWhileTheRoomIsOnScreenIsLookedAtOnce() {
    let (state, outputs) = M.transition(.calm(Self.context(shown: true)), .news([Self.hid]))
    #expect(
      state
        == .looking(Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 1)))
    #expect(outputs == [.wait(1)])
  }

  @Test func theWaitEndsTheFirstLook() {
    let looking = Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 2)
    let (state, outputs) = M.transition(.looking(looking), .waited(2))
    #expect(state == .lingering(looking))
    #expect(outputs.isEmpty)
    #expect(state.light == .quiet)
  }

  @Test func leavingTheRoomEndsTheFirstLook() {
    let looking = Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 2)
    var after = looking
    after.shown = false
    #expect(M.transition(.looking(looking), .shown(false)) == (.lingering(after), []))
  }

  @Test func comingBackToALookedMoveStaysQuiet() {
    let lingering = Self.context(news: [Self.hid], looked: [Self.hid.key], wait: 2)
    var after = lingering
    after.shown = true
    #expect(M.transition(.lingering(lingering), .shown(true)) == (.lingering(after), []))
  }

  @Test func anotherMoveGetsAFirstLookOfItsOwn() {
    let lingering = Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 2)
    let (state, outputs) = M.transition(.lingering(lingering), .news([Self.hid, Self.drew]))
    #expect(
      state
        == .looking(
          Self.context(
            news: [Self.hid, Self.drew], looked: [Self.hid.key, Self.drew.key], shown: true, wait: 3
          )))
    #expect(outputs == [.wait(3)])
  }

  @Test func aMoveDuringTheFirstLookRestartsItsWait() {
    let looking = Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 2)
    let (state, outputs) = M.transition(.looking(looking), .news([Self.hid, Self.drew]))
    #expect(outputs == [.wait(3)])
    #expect(M.transition(state, .waited(2)) == (state, []))
  }

  @Test func theSameNewsAgainKeepsTheFirstLookGoing() {
    let looking = Self.context(news: [Self.hid], looked: [Self.hid.key], shown: true, wait: 2)
    #expect(M.transition(.looking(looking), .news([Self.hid])) == (.looking(looking), []))
  }

  @Test func aMoveThatIsOverGoesDark() {
    let lingering = Self.context(news: [Self.hid], looked: [Self.hid.key], wait: 2)
    let (state, outputs) = M.transition(.lingering(lingering), .news([]))
    #expect(state == .calm(Self.context(wait: 2)))
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [
    M.State.calm(context(news: [])),
    .fresh(context(news: [hid])),
    .looking(context(news: [hid], looked: [hid.key], shown: true, wait: 1)),
    .lingering(context(news: [hid], looked: [hid.key], wait: 1)),
  ])
  func openingSeesEverythingAndExplainsOnce(state: M.State) {
    var before = state.context
    before.memory.explained = false
    let opened = Self.reopen(state, with: before)
    let (next, outputs) = M.transition(opened, .opened)
    var after = before
    after.memory = M.Memory(seen: before.news.map(\.key), explained: true)
    after.looked = []
    #expect(next == .open(after, explains: true))
    #expect(outputs == [.remember(after.memory)])
    #expect(next.light == .off)
    #expect(next.waiting == nil)
  }

  @Test func theLineShowsOnlyTheFirstTime() {
    let (next, _) = M.transition(.calm(Self.context(explained: true)), .opened)
    #expect(next == .open(Self.context(explained: true), explains: false))
  }

  @Test func closingLeavesItDark() {
    let open = Self.context(seen: [Self.hid.key], news: [Self.hid], shown: true)
    #expect(M.transition(.open(open, explains: false), .closed) == (.calm(open), []))
  }

  @Test func seenMovesStayDarkAfterALaunch() {
    let state = M.initial(M.Memory(seen: [Self.hid.key], explained: true))
    let (next, outputs) = M.transition(state, .news([Self.hid]))
    #expect(next == .calm(Self.context(seen: [Self.hid.key], news: [Self.hid])))
    #expect(outputs.isEmpty)
  }

  @Test func newsWhileOpenIsSeenAtOnce() {
    let open = Self.context(seen: [Self.hid.key], news: [Self.hid])
    let (next, outputs) = M.transition(.open(open, explains: false), .news([Self.hid, Self.drew]))
    var after = open
    after.news = [Self.hid, Self.drew]
    after.memory.seen = [Self.hid.key, Self.drew.key]
    #expect(next == .open(after, explains: false))
    #expect(outputs == [.remember(after.memory)])
  }

  @Test func theSameNewsWhileOpenWritesNothing() {
    let open = Self.context(seen: [Self.hid.key], news: [Self.hid])
    #expect(
      M.transition(.open(open, explains: true), .news([Self.hid])) == (
        .open(open, explains: true), []
      ))
  }

  @Test func theMemoryKeepsOnlyTheLatestMoves() {
    let old = (0..<M.remembered).map { "old\($0)" }
    let (next, _) = M.transition(.calm(Self.context(seen: old, news: [Self.hid])), .opened)
    #expect(next.context.memory.seen.count == M.remembered)
    #expect(next.context.memory.seen.last == Self.hid.key)
    #expect(!next.context.memory.seen.contains("old0"))
  }

  /// A stale or foreign wait, a second open, and a close with no sheet change nothing.
  @Test(arguments: [
    (
      M.State.looking(context(news: [hid], looked: [hid.key], shown: true, wait: 3)),
      M.Event.waited(2)
    ),
    (.calm(context()), .waited(1)),
    (.fresh(context(news: [hid])), .waited(1)),
    (.lingering(context(news: [hid], looked: [hid.key])), .waited(0)),
    (.open(context(), explains: false), .waited(1)),
    (.open(context(), explains: true), .opened),
    (.calm(context()), .closed),
    (.fresh(context(news: [hid])), .closed),
    (.looking(context(news: [hid], looked: [hid.key], shown: true, wait: 1)), .closed),
    (.lingering(context(news: [hid], looked: [hid.key])), .closed),
  ])
  func rejected(state: M.State, event: M.Event) {
    #expect(M.transition(state, event) == (state, []))
  }

  private static func reopen(_ state: M.State, with context: M.Context) -> M.State {
    switch state {
    case .calm: .calm(context)
    case .fresh: .fresh(context)
    case .looking: .looking(context)
    case .lingering: .lingering(context)
    case .open(_, let explains): .open(context, explains: explains)
    }
  }
}
