import BilletKit
import KitchenInterface
import Testing

@testable import FeatureKitchen

/// Runs `events` through a machine from `state`, gathering every output.
private func run<M: Machine>(_ machine: M.Type, _ state: M.State, _ events: [M.Event]) -> (
  M.State, [M.Output]
) {
  var state = state
  var outputs: [M.Output] = []
  for event in events {
    let (next, out) = M.transition(state, event)
    state = next
    outputs += out
  }
  return (state, outputs)
}

@Suite struct ChopTests {
  @Test func aCutOnALineTakesItFullMarks() {
    // Four pieces: lines at 0.25, 0.5, 0.75.
    let (state, outputs) = run(ChopMachine.self, ChopMachine.start(pieces: 4), [.cut(at: 0.25)])
    #expect(outputs == [.cut(line: 0, score: 100)])
    guard case .chopping(let board) = state else {
      Issue.record("not chopping")
      return
    }
    #expect(board.cuts == [0: 100])
  }

  @Test func aCutNearALineScoresByHowNear() {
    let (_, outputs) = run(ChopMachine.self, ChopMachine.start(pieces: 4), [.cut(at: 0.55)])
    #expect(outputs == [.cut(line: 1, score: 70)])
  }

  @Test func aCutTakesTheNearestLineStillUncut() {
    let (_, outputs) = run(
      ChopMachine.self, ChopMachine.start(pieces: 4), [.cut(at: 0.5), .cut(at: 0.45)])
    #expect(outputs == [.cut(line: 1, score: 100), .missed])
  }

  @Test func aCutFarFromEveryLineIsAMissAndThreeMissesEndIt() {
    let start = ChopMachine.start(pieces: 4)
    let (state, outputs) = run(
      ChopMachine.self, start, [.cut(at: 0.05), .cut(at: 0.95), .cut(at: 0.37)])
    #expect(outputs.prefix(3) == [.missed, .missed, .missed])
    #expect(outputs.last == .finished(StepResult(score: 0)))
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score == 0)
  }

  @Test func cuttingEveryLineFinishesWithTheMeanAndThenIgnoresCuts() {
    let start = ChopMachine.start(pieces: 2)
    let (state, outputs) = run(ChopMachine.self, start, [.cut(at: 0.5)])
    #expect(outputs.last == .finished(StepResult(score: 100)))
    #expect(ChopMachine.transition(state, .cut(at: 0.5)) == (state, []))
  }
}

@Suite struct PaceTests {
  /// One second of steady turning at `pace` turns a second, in ten ticks.
  private func second(_ pace: Double) -> [PaceMachine.Event] {
    Array(repeating: [PaceMachine.Event.turned(pace / 10), .tick(0.1)], count: 10).flatMap { $0 }
  }

  @Test func steadyWhiskingFinishesFullMarks() {
    let events = (0..<6).flatMap { _ in second(1.5) }
    let (state, outputs) = run(PaceMachine.self, PaceMachine.start(.whisk), events)
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result == StepResult(score: 100))
    #expect(outputs.filter { $0 == .splashed }.isEmpty)
  }

  @Test func tooFastSplashesOnceASecond() {
    let (state, outputs) = run(PaceMachine.self, PaceMachine.start(.whisk), second(5) + second(5))
    #expect(outputs.filter { $0 == .splashed }.count == 2)
    guard case .going(let bowl) = state else {
      Issue.record("finished")
      return
    }
    #expect(bowl.progress == 0)
  }

  @Test func aStillPotHeatsUpAndBurns() {
    let toBurn = (1 - PaceMachine.startHeat) / PaceMachine.heatRise
    let ticks = Array(repeating: PaceMachine.Event.tick(0.5), count: Int(toBurn / 0.5) + 2)
    let (state, outputs) = run(PaceMachine.self, PaceMachine.start(.stir), ticks)
    #expect(outputs.last == .finished(.burntFood))
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.burnt)
  }

  @Test func stirringKeepsThePotInItsBand() {
    let events = (0..<6).flatMap { _ in second(1.5) }
    let (state, _) = run(PaceMachine.self, PaceMachine.start(.stir), events)
    guard case .done(let bowl, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(!result.burnt)
    #expect(bowl.heat < PaceMachine.startHeat)
  }

  @Test func aDoneBowlIgnoresEverything() {
    let done = PaceMachine.State.done(PaceMachine.Bowl(kind: .whisk), StepResult(score: 50))
    #expect(PaceMachine.transition(done, .turned(3)) == (done, []))
    #expect(PaceMachine.transition(done, .tick(1)) == (done, []))
  }
}

@Suite struct HeatTests {
  @Test func aPancakeTossedInTheWindowAndCaughtTwiceScoresWell() {
    // The golden window's middle, 0.725, comes after 0.725 / 0.12 s.
    let side: [HeatMachine.Event] = [.tick(0.725 / 0.12), .turned, .landed(off: 0)]
    let (state, outputs) = run(HeatMachine.self, HeatMachine.start(.fry(sides: 2)), side + side)
    #expect(outputs.count == 5)
    guard case .done(let pan, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(pan.sides == [100, 100])
    #expect(result.score == 100)
  }

  @Test func aLandingOnTheRimCostsALittle() {
    let (_, outputs) = run(
      HeatMachine.self, HeatMachine.start(.fry(sides: 1)),
      [.tick(0.725 / 0.12), .turned, .landed(off: 1)])
    #expect(
      outputs == [.tossed(score: 100), .flipped(score: 80), .finished(StepResult(score: 80))])
  }

  @Test func inTheAirItBrownsNoFurtherAndCannotBeTossedAgain() {
    let (state, outputs) = run(
      HeatMachine.self, HeatMachine.start(.fry(sides: 1)), [.tick(2), .turned, .tick(10), .turned])
    #expect(outputs.count == 1)
    guard case .cooking(let pan) = state else {
      Issue.record("not cooking")
      return
    }
    #expect(pan.airborne)
    #expect(abs(pan.brown - 0.24) < 1e-9)
  }

  @Test func aLandingWithNothingTossedIsIgnored() {
    let start = HeatMachine.start(.fry(sides: 1))
    #expect(HeatMachine.transition(start, .landed(off: 0)) == (start, []))
  }

  @Test func leftOnTheHeatItBurns() {
    let (state, outputs) = run(HeatMachine.self, HeatMachine.start(.fry(sides: 1)), [.tick(8.5)])
    #expect(outputs == [.burnt, .finished(.burntFood)])
    #expect(HeatMachine.transition(state, .turned).1.isEmpty)
  }

  @Test func theOvenBrownsOnItsOwnAndOneTapOpensIt() {
    let (state, outputs) = run(HeatMachine.self, HeatMachine.start(.bake), [.tick(6.6), .turned])
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score >= 95)
    #expect(outputs.first == .flipped(score: result.score))
  }

  @Test func openingTooEarlyLeavesItRaw() {
    let (state, _) = run(HeatMachine.self, HeatMachine.start(.bake), [.tick(1), .turned])
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score == 0)
    #expect(!result.burnt)
  }

  @Test func theGoldenWindowFallsOffOnBothSides() {
    #expect(GoldenWindow.score(0.725) == 100)
    #expect(GoldenWindow.score(0.6) == 70)
    #expect(GoldenWindow.score(0.4) == 35)
    #expect(GoldenWindow.score(0.1) == 0)
    #expect(GoldenWindow.score(0.99) < 30)
  }
}

@Suite struct MixTests {
  @Test func holdingTheBandAddsEveryPartInOrder() {
    var state = MixMachine.start(parts: 3, seed: 0)
    var outputs: [MixMachine.Output] = []
    for _ in 0..<300 {
      guard case .mixing(let mixer) = state else { break }
      // The finger cancels the wander, as a player watching the needle does, and drops each part when it is ready.
      var (next, out) = MixMachine.transition(state, .lever(0.55 - mixer.drift))
      outputs += out
      if mixer.added < mixer.ready {
        (next, out) = MixMachine.transition(next, .drop)
        outputs += out
      }
      (next, out) = MixMachine.transition(next, .tick(0.05))
      state = next
      outputs += out
    }
    #expect(outputs.prefix(3) == [.added(0), .added(1), .added(2)])
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score >= 90)
  }

  @Test func untouchedItNeverStartsMixing() {
    let ticks = Array(repeating: MixMachine.Event.tick(0.5), count: 40)
    let (state, outputs) = run(MixMachine.self, MixMachine.start(parts: 3, seed: 11), ticks)
    #expect(outputs.isEmpty)
    guard case .mixing(let mixer) = state else {
      Issue.record("finished")
      return
    }
    #expect(mixer.progress == 0)
  }

  @Test func theBatterWaitsForTheNextPartWithoutScoringTheWait() {
    var state = MixMachine.start(parts: 2, seed: 0)
    state = MixMachine.transition(state, .drop).0
    for _ in 0..<200 {
      guard case .mixing(let mixer) = state else { break }
      state = MixMachine.transition(state, .lever(0.55 - mixer.drift)).0
      state = MixMachine.transition(state, .tick(0.05)).0
    }
    guard case .mixing(let mixer) = state else {
      Issue.record("finished without its second part")
      return
    }
    #expect(mixer.waiting)
    #expect(mixer.progress == 0.5)
    #expect(mixer.ready == 2)
    #expect(mixer.seconds < 4)
  }

  @Test func aDropBeforeThePartIsReadyIsIgnored() {
    let (state, outputs) = run(
      MixMachine.self, MixMachine.start(parts: 2, seed: 0), [.drop, .drop])
    #expect(outputs == [.added(0)])
    guard case .mixing(let mixer) = state else {
      Issue.record("finished")
      return
    }
    #expect(mixer.added == 1)
  }

  @Test func tooSlowItNeverFinishesAndTheTimeOutsideCosts() {
    let (state, _) = run(
      MixMachine.self, MixMachine.start(parts: 2, seed: 7),
      [.drop, .lever(0)] + Array(repeating: .tick(0.5), count: 20))
    guard case .mixing(let mixer) = state else {
      Issue.record("finished")
      return
    }
    #expect(mixer.progress == 0)
    #expect(mixer.outside > 9)
  }
}

@Suite struct BlendTests {
  /// Holds the button for `run` seconds, then rests `rest`, in tenth-second ticks.
  private func burst(_ run: Double, rest: Double) -> [BlendMachine.Event] {
    [.pressed] + Array(repeating: .tick(0.1), count: Int(run * 10)) + [.released]
      + Array(repeating: .tick(0.1), count: Int(rest * 10))
  }

  @Test func burstsBlendWithoutSpilling() {
    let events = Array(repeating: burst(1.5, rest: 1), count: 4).flatMap { $0 }
    let (state, outputs) = run(BlendMachine.self, BlendMachine.start, events)
    #expect(!outputs.contains(.spilled))
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score == 100)
  }

  @Test func holdingOnLiftsTheLidAfterItWobbles() {
    var state = BlendMachine.transition(BlendMachine.start, .pressed).0
    var wobbled = false
    var outputs: [BlendMachine.Output] = []
    for _ in 0..<31 {
      let (next, out) = BlendMachine.transition(state, .tick(0.1))
      state = next
      outputs += out
      if case .blending(let jar) = state, jar.wobbling, outputs.isEmpty { wobbled = true }
    }
    #expect(wobbled)
    #expect(outputs == [.spilled])
    guard case .blending(let jar) = state else {
      Issue.record("finished")
      return
    }
    #expect(jar.spills == 1)
  }

  @Test func atRestNothingBlends() {
    let (state, outputs) = run(
      BlendMachine.self, BlendMachine.start, Array(repeating: .tick(0.5), count: 10))
    #expect(outputs.isEmpty)
    #expect(state == BlendMachine.start)
  }
}

@Suite struct PlateTests {
  @Test func partsInTicketOrderThenAGarnish() {
    let start = PlateMachine.start([.bread, .egg])
    let (state, outputs) = run(
      PlateMachine.self, start, [.placed(.bread), .placed(.egg), .garnished(.herb)])
    #expect(
      outputs == [
        .accepted(.bread), .accepted(.egg), .finished(StepResult(score: 100, garnish: .herb)),
      ])
    guard case .done = state else {
      Issue.record("not done")
      return
    }
  }

  @Test func aPartOutOfTurnSlidesBackAndCosts() {
    let start = PlateMachine.start([.bread, .egg])
    let (state, outputs) = run(
      PlateMachine.self, start, [.placed(.egg), .placed(.bread), .placed(.egg), .garnished(.none)])
    #expect(outputs.first == .refused(.egg))
    #expect(outputs.last == .finished(StepResult(score: 80, garnish: Garnish.none)))
    #expect(PlateMachine.transition(state, .placed(.egg)).1.isEmpty)
  }

  @Test func aGarnishBeforeThePartsIsIgnoredAndPartsAfterAreToo() {
    let start = PlateMachine.start([.fish])
    #expect(PlateMachine.transition(start, .garnished(.heart)) == (start, []))
    let (garnishing, _) = PlateMachine.transition(start, .placed(.fish))
    #expect(PlateMachine.transition(garnishing, .placed(.fish)) == (garnishing, []))
  }
}
