import BilletKit
import Foundation

/// Mix: the stand mixer's speed wanders on its own; the finger sets its notched speed lever to
/// hold the batter's ripple in the band. The ticket's parts go in by hand, one at a time in its
/// order, each once the batter has come far enough for it; while the next part waits on the
/// shelf the batter goes no further. Too slow leaves lumps, too fast splatters; both cost.
public enum MixMachine: Machine {
  public struct Mixer: Equatable, Sendable {
    /// How many parts go in, in the ticket's order.
    public let parts: Int
    /// 0...1, where the finger set the lever. It starts low, below the band even at the wander's top, so the
    /// batter comes together only once the player brings the speed up.
    public internal(set) var lever = 0.15
    /// The wander added to the lever, from the seed.
    public internal(set) var drift = 0.0
    public internal(set) var progress = 0.0
    public internal(set) var added = 0
    public internal(set) var outside = 0.0
    public internal(set) var seconds = 0.0
    let phase: Double

    init(parts: Int, seed: UInt64) {
      self.parts = max(parts, 1)
      phase = Double(seed % 628) / 100
    }

    /// 0...1, what the bowl gets.
    public var speed: Double { min(max(lever + drift, 0), 1) }

    public var inBand: Bool { MixMachine.band.contains(speed) }

    /// The parts the batter is ready for: the first at once, each next once the batter has come its share.
    public var ready: Int { min(Int(progress * Double(parts) + 1e-9) + 1, parts) }

    /// How far the batter can come with the parts in so far.
    var reach: Double { Double(added) / Double(parts) }

    /// Waiting on the next part by hand: the batter has come as far as the parts in let it.
    public var waiting: Bool { added < parts && progress >= reach - 1e-9 }

    var result: StepResult {
      let share = seconds > 0 ? outside / seconds : 0
      return StepResult(score: max(Int(100 - share * MixMachine.outsideCost), MixMachine.floor))
    }
  }

  public enum State: Equatable, Sendable {
    case mixing(Mixer)
    case done(Mixer, StepResult)
  }

  public enum Event: Equatable, Sendable {
    case tick(Double)
    case lever(Double)
    /// The next part was dropped into the bowl.
    case drop
  }

  public enum Output: Equatable, Sendable {
    /// The part at this place in the ticket went in.
    case added(Int)
    case finished(StepResult)
  }

  public static let band = 0.42...0.68
  static let needs = 6.0
  /// The wander's size and its pace, in radians a second.
  static let wander = 0.22
  static let wanderPace = 0.9
  /// Points lost if the whole time were spent outside the band.
  static let outsideCost = 90.0
  static let floor = 30

  public static func start(parts: Int, seed: UInt64) -> State {
    .mixing(Mixer(parts: parts, seed: seed))
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .done:
      return (state, [])
    case .mixing(var mixer):
      switch event {
      case .lever(let value):
        mixer.lever = min(max(value, 0), 1)
        return (.mixing(mixer), [])
      case .drop:
        guard mixer.added < mixer.ready else { return (.mixing(mixer), []) }
        mixer.added += 1
        return (.mixing(mixer), [.added(mixer.added - 1)])
      case .tick(let dt):
        return tick(mixer, max(dt, 0))
      }
    }
  }

  private static func tick(_ before: Mixer, _ dt: Double) -> (State, [Output]) {
    var mixer = before
    let t = (mixer.seconds + dt) * wanderPace + mixer.phase
    mixer.drift = wander * (sin(t) * 0.7 + sin(t * 2.3 + 1) * 0.3)
    // Time spent waiting for a part is the player's, not the mixer's: it is not scored.
    guard !mixer.waiting else { return (.mixing(mixer), []) }
    mixer.seconds += dt
    if mixer.inBand {
      mixer.progress = min(mixer.progress + dt / needs, mixer.reach)
    } else {
      mixer.outside += dt
    }
    guard mixer.progress >= 1 else { return (.mixing(mixer), []) }
    return (.done(mixer, mixer.result), [.finished(mixer.result)])
  }
}
