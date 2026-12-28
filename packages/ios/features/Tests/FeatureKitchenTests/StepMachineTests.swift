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
  @Test func aTapOnALineCutsItFullMarks() {
    // Four pieces: lines at 0.25, 0.5, 0.75. The knife reaches 0.25 after 0.25/0.9 s.
    let (state, outputs) = run(
      ChopMachine.self, ChopMachine.start(pieces: 4), [.tick(0.25 / 0.9), .tap])
    #expect(outputs == [.cut(line: 0, score: 100)])
    guard case .chopping(let board) = state else {
      Issue.record("not chopping")
      return
    }
    #expect(board.cuts == [0: 100])
  }

  @Test func aTapFarFromEveryLineIsAMissAndThreeMissesEndIt() {
    let start = ChopMachine.start(pieces: 4)
    let (state, outputs) = run(ChopMachine.self, start, [.tap, .tap, .tap])
    #expect(outputs.prefix(3) == [.missed, .missed, .missed])
    #expect(outputs.last == .finished(StepResult(score: 0)))
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score == 0)
  }

  @Test func theKnifeBouncesAtTheEnds() {
    let (state, _) = run(ChopMachine.self, ChopMachine.start(pieces: 2), [.tick(1.2 / 0.9)])
    guard case .chopping(let board) = state else {
      Issue.record("not chopping")
      return
    }
    #expect(!board.rightward)
    #expect(abs(board.knife - 0.8) < 1e-6)
  }

  @Test func cuttingEveryLineFinishesWithTheMean() {
    let start = ChopMachine.start(pieces: 2)
    let (state, outputs) = run(ChopMachine.self, start, [.tick(0.5 / 0.9), .tap])
    #expect(outputs.last == .finished(StepResult(score: 100)))
    #expect(ChopMachine.transition(state, .tap).1.isEmpty)
    #expect(ChopMachine.transition(state, .tick(1)).0 == state)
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
    let ticks = Array(repeating: PaceMachine.Event.tick(0.5), count: 14)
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
  @Test func aPancakeFlippedTwiceInTheWindowScoresWell() {
    let side: [HeatMachine.Event] = [.held, .tick(3.6), .released, .turned]
    let (state, outputs) = run(HeatMachine.self, HeatMachine.start(.fry(sides: 2)), side + side)
    #expect(outputs.count == 3)
    guard case .done(let pan, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(pan.sides.count == 2)
    #expect(result.score >= 95)
  }

  @Test func offTheHeatItBarelyBrowns() {
    let (state, _) = run(HeatMachine.self, HeatMachine.start(.fry(sides: 1)), [.tick(10)])
    guard case .cooking(let pan) = state else {
      Issue.record("not cooking")
      return
    }
    #expect(pan.brown < GoldenWindow.raw)
  }

  @Test func heldTooLongItBurns() {
    let (state, outputs) = run(
      HeatMachine.self, HeatMachine.start(.fry(sides: 1)), [.held, .tick(5.5)])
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
    for _ in 0..<200 {
      guard case .mixing(let mixer) = state else { break }
      // The finger cancels the wander, as a player watching the needle does.
      let (afterLever, _) = MixMachine.transition(state, .lever(0.55 - mixer.drift))
      let (next, out) = MixMachine.transition(afterLever, .tick(0.05))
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

  @Test func leftAloneTooSlowItNeverFinishes() {
    let (state, _) = run(
      MixMachine.self, MixMachine.start(parts: 2, seed: 7),
      [.lever(0)] + Array(repeating: .tick(0.5), count: 20))
    guard case .mixing(let mixer) = state else {
      Issue.record("finished")
      return
    }
    #expect(mixer.added == 0)
    #expect(mixer.outside > 9)
  }
}

@Suite struct BlendTests {
  @Test func steadyPulsesBlendWithoutSpilling() {
    let events = Array(repeating: [BlendMachine.Event.pulse, .tick(0.6)], count: 10).flatMap { $0 }
    let (state, outputs) = run(BlendMachine.self, BlendMachine.start, events)
    #expect(!outputs.contains(.spilled))
    guard case .done(_, let result) = state else {
      Issue.record("not done")
      return
    }
    #expect(result.score == 100)
  }

  @Test func rapidPulsesLiftTheLid() {
    let (state, outputs) = run(BlendMachine.self, BlendMachine.start, [.pulse, .pulse, .pulse])
    #expect(outputs.contains(.spilled))
    guard case .blending(let jar) = state else {
      Issue.record("finished")
      return
    }
    #expect(jar.spills == 1)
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
