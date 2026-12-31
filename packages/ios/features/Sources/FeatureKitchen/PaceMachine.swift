import BilletKit

/// Whisk and stir: draw circles in the bowl or the pot. The pace needle follows how fast the
/// finger goes round; while it is in the band the food comes together. Too fast splashes.
///
/// Stirring sits on the stove: the pot's heat creeps up while the spoon is still and comes down
/// while it goes round, and a pot that reaches the top burns. Whisking has no heat.
public enum PaceMachine: Machine {
  public enum Kind: Equatable, Sendable {
    case whisk, stir
  }

  public struct Bowl: Equatable, Sendable {
    public let kind: Kind
    /// Turns a second, smoothed.
    public internal(set) var pace = 0.0
    /// 0...1: how far the food has come together.
    public internal(set) var progress = 0.0
    /// 0...1 on the stove; always 0 for a whisk.
    public internal(set) var heat: Double
    public internal(set) var splashes = 0
    public internal(set) var seconds = 0.0
    /// Seconds since the last splash, so one fast turn splashes once.
    var sinceSplash = 9.0
    /// Turns swept since the last tick.
    var swept = 0.0

    init(kind: Kind) {
      self.kind = kind
      heat = kind == .stir ? PaceMachine.startHeat : 0
    }

    public var inBand: Bool {
      pace >= PaceMachine.band.lowerBound && pace <= PaceMachine.band.upperBound
    }

    public var heatInBand: Bool { PaceMachine.heatBand.contains(heat) }

    var result: StepResult {
      let slow = max(seconds - PaceMachine.quick, 0) * PaceMachine.slowCost
      let score = 100 - Double(splashes * PaceMachine.splashCost) - slow
      return StepResult(score: max(Int(score), PaceMachine.floor))
    }
  }

  public enum State: Equatable, Sendable {
    case going(Bowl)
    case done(Bowl, StepResult)
  }

  public enum Event: Equatable, Sendable {
    case tick(Double)
    /// The finger went this many turns round since the last one (either way).
    case turned(Double)
  }

  public enum Output: Equatable, Sendable {
    case splashed
    case finished(StepResult)
  }

  /// Turns a second the needle wants: about one to two.
  static let band = 0.9...2.2
  static let splashPace = 3.2
  /// Seconds in the band to finish.
  static let needs = 4.0
  /// Finishing in this many seconds scores full marks; each second more costs `slowCost`.
  static let quick = 7.0
  static let slowCost = 3.0
  static let splashCost = 10
  static let floor = 30
  /// How quickly the needle follows the finger: the share of the gap closed a second.
  static let follow = 6.0
  static let startHeat = 0.45
  static let heatBand = 0.3...0.75
  /// Heat a second while the spoon is still: from `startHeat` a still pot burns in about eleven seconds, time to
  /// read the hint and start stirring once the food is in.
  static let heatRise = 0.05
  static let heatFall = 0.12
  /// Where steady stirring holds the pot, inside `heatBand`.
  static let simmer = 0.35

  public static func start(_ kind: Kind) -> State { .going(Bowl(kind: kind)) }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .done:
      return (state, [])
    case .going(var bowl):
      switch event {
      case .turned(let turns):
        bowl.swept += abs(turns)
        return (.going(bowl), [])
      case .tick(let dt):
        return tick(bowl, max(dt, 0))
      }
    }
  }

  private static func tick(_ before: Bowl, _ dt: Double) -> (State, [Output]) {
    guard dt > 0 else { return (.going(before), []) }
    var bowl = before
    let measured = bowl.swept / dt
    bowl.swept = 0
    bowl.pace += (measured - bowl.pace) * min(follow * dt, 1)
    bowl.seconds += dt
    bowl.sinceSplash += dt
    var outputs: [Output] = []
    if bowl.pace > splashPace, bowl.sinceSplash > 1 {
      bowl.splashes += 1
      bowl.sinceSplash = 0
      outputs.append(.splashed)
    }
    if bowl.kind == .stir {
      // Stirring brings the pot down to a simmer, never off it; a still spoon lets it climb.
      if bowl.pace >= band.lowerBound {
        bowl.heat = max(bowl.heat - heatFall * dt, simmer)
      } else {
        bowl.heat += heatRise * dt
      }
      if bowl.heat >= 1 {
        let burnt = StepResult.burntFood
        return (.done(bowl, burnt), outputs + [.finished(burnt)])
      }
    }
    let cooking = bowl.kind == .whisk || bowl.heatInBand
    if bowl.inBand, cooking { bowl.progress = min(bowl.progress + dt / needs, 1) }
    guard bowl.progress >= 1 else { return (.going(bowl), outputs) }
    return (.done(bowl, bowl.result), outputs + [.finished(bowl.result)])
  }
}
