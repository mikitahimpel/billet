import KitchenInterface
import RoomInterface
import Testing
import Wire

struct PlayAccessMachineTests {
  typealias M = PlayAccessMachine

  static let offered = PlayResponse(
    plus: .offered,
    games: [
      PlayGameAccess(game: .sudoku, access: .freeGameLeft),
      PlayGameAccess(game: .checkers, access: .locked),
    ])
  static let plus = PlayResponse(
    plus: .active, games: [PlayGameAccess(game: .checkers, access: .plus)])

  static let states: [M.State] = [
    .unknown, .asking(known: nil), .asking(known: offered), .known(offered), .off,
  ]
  static let events: [M.Event] = [.ask, .answered(plus), .off, .failed]

  /// Every state and event, rejected ones included: what each pair leads to.
  static func expected(_ state: M.State, _ event: M.Event) -> (M.State, [M.Output]) {
    switch (state, event) {
    case (.unknown, .ask), (.off, .ask): (.asking(known: nil), [.fetch])
    case (.known(let response), .ask): (.asking(known: response), [.fetch])
    case (.asking, .ask): (state, [])
    case (.asking, .answered(let response)): (.known(response), [])
    case (.asking, .off): (.off, [])
    case (.asking(known: nil), .failed): (.unknown, [])
    case (.asking(known: .some(let known)), .failed): (.known(known), [])
    default: (state, [])
    }
  }

  @Test(arguments: states, events)
  func transitionTable(state: M.State, event: M.Event) {
    let (next, outputs) = M.transition(state, event)
    let (wanted, wantedOutputs) = Self.expected(state, event)
    #expect(next == wanted)
    #expect(outputs == wantedOutputs)
  }

  @Test func asksOnceWhileAnAskIsOut() {
    let (asking, first) = M.transition(M.initial, .ask)
    #expect(first == [.fetch])
    let (still, second) = M.transition(asking, .ask)
    #expect(still == asking)
    #expect(second.isEmpty)
  }

  @Test func keepsTheLastAnswerWhileAskingAndAfterAFailure() {
    let (asking, _) = M.transition(.known(Self.offered), .ask)
    #expect(asking.access(of: .checkers) == .locked)
    let (failed, _) = M.transition(asking, .failed)
    #expect(failed == .known(Self.offered))
  }

  @Test func locksNothingBeforeAnAnswerOrWithThePlaceOff() {
    for state in [M.State.unknown, .asking(known: nil), .off] {
      for game in PlayGame.allCases {
        #expect(state.access(of: game) == .free)
      }
    }
  }

  static let kitchen = PlayResponse(
    plus: .offered, games: [],
    kitchen: PlayKitchen(
      recipes: [
        PlayRecipeAccess(recipe: Recipe.cake.rawValue, access: .locked),
        PlayRecipeAccess(recipe: Recipe.salad.rawValue, access: .free),
      ],
      appliances: [
        PlayApplianceAccess(appliance: ApplianceId("mixer"), access: .plus),
        PlayApplianceAccess(appliance: ApplianceId("oven"), access: .owned),
      ]))

  @Test func locksTheKitchenOnlyWhereTheServerSaid() {
    let state = M.State.known(Self.kitchen)
    #expect(state.access(of: Recipe.cake) == .locked)
    #expect(state.access(of: Recipe.smoothie) == .free)
    #expect(state.access(of: Appliance.mixer) == .plus)
    #expect(state.access(of: Appliance.oven) == .owned)
    #expect(state.access(of: Appliance.stove) == .buyable)
    #expect(state.kitchenGate == KitchenGate(lockedRecipes: [.cake], plusAppliances: [.mixer]))
  }

  @Test func keepsTheKitchenLockedWhileAskingAgain() {
    let (asking, _) = M.transition(.known(Self.kitchen), .ask)
    #expect(asking.kitchenGate.plusAppliances == [.mixer])
    let (failed, _) = M.transition(asking, .failed)
    #expect(failed.kitchenGate.lockedRecipes == [.cake])
  }

  @Test func locksNoKitchenBeforeAnAnswerWithThePlaceOffOrFromAnOlderServer() {
    let older = M.State.known(Self.offered)
    for state in [M.State.unknown, .asking(known: nil), .off, older] {
      #expect(state.kitchenGate == KitchenGate())
      for recipe in Recipe.allCases { #expect(state.access(of: recipe) == .free) }
      for appliance in Appliance.allCases { #expect(state.access(of: appliance) == .buyable) }
    }
  }

  @Test func readsAGameTheServerLeftOutAsOpen() {
    #expect(M.State.known(Self.offered).access(of: .story) == .free)
    #expect(M.State.known(Self.offered).access(of: .sudoku) == .freeGameLeft)
  }

  @Test(arguments: [
    (PlayAccess.free, PlayRowMark.plain), (.freeGameLeft, .firstFree), (.plus, .plain),
    (.locked, .plus),
  ])
  func rowMark(access: PlayAccess, mark: PlayRowMark) {
    #expect(PlayRowMark(access) == mark)
  }

  @Test(arguments: [
    (PlayAccess.free, false, PlayTap.open), (.free, true, .open),
    (.freeGameLeft, false, .open), (.freeGameLeft, true, .open),
    (.plus, false, .open), (.plus, true, .open),
    (.locked, false, .locked), (.locked, true, .open),
  ])
  func tap(access: PlayAccess, going: Bool, tap: PlayTap) {
    #expect(PlayTap(access, going: going) == tap)
  }

  @Test func aNewGameInsideALockedOneOpensTheLockedPage() {
    #expect(PlayTap.newGame(.locked) == .locked)
    #expect(PlayTap.newGame(.freeGameLeft) == .open)
  }
}
