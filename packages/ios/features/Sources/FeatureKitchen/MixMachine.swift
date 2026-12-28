import BilletKit
import Foundation

/// Mix: the stand mixer's speed wanders on its own; the finger drags its lever to hold the batter's
/// ripple in the band. While it is in the band the batter comes together and the ticket's parts go
/// in one by one, in the ticket's order. Too slow leaves lumps, too fast splatters; both cost.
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
  }

  public enum Output: Equatable, Sendable {
    /// The part at this place in the ticket went in.
    case added(Int)
    case finished(StepResult)
  }

  static let band = 0.42...0.68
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
      case .tick(let dt):
        return tick(mixer, max(dt, 0))
      }
    }
  }

  private static func tick(_ before: Mixer, _ dt: Double) -> (State, [Output]) {
    var mixer = before
    mixer.seconds += dt
    let t = mixer.seconds * wanderPace + mixer.phase
    mixer.drift = wander * (sin(t) * 0.7 + sin(t * 2.3 + 1) * 0.3)
    var outputs: [Output] = []
    if mixer.inBand {
      mixer.progress = min(mixer.progress + dt / needs, 1)
    } else {
      mixer.outside += dt
    }
    let due = Int(mixer.progress * Double(mixer.parts) + 1e-9)
    while mixer.added < min(due, mixer.parts) {
      outputs.append(.added(mixer.added))
      mixer.added += 1
    }
    guard mixer.progress >= 1 else { return (.mixing(mixer), outputs) }
    return (.done(mixer, mixer.result), outputs + [.finished(mixer.result)])
  }
}
