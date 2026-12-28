import BilletKit

/// Blend: each tap is a pulse that breaks the chunks down and builds pressure under the lid; the
/// pressure eases off between taps. Tap in a steady rhythm and the jar turns smooth; tap too fast
/// and the lid lifts and spills.
public enum BlendMachine: Machine {
  public struct Jar: Equatable, Sendable {
    /// 1 whole ... 0 smooth.
    public internal(set) var chunks = 1.0
    /// 0...1; at 1 the lid lifts.
    public internal(set) var pressure = 0.0
    public internal(set) var spills = 0

    var result: StepResult {
      StepResult(score: max(100 - spills * BlendMachine.spillCost, BlendMachine.floor))
    }
  }

  public enum State: Equatable, Sendable {
    case blending(Jar)
    case done(Jar, StepResult)
  }

  public enum Event: Equatable, Sendable {
    case tick(Double)
    case pulse
  }

  public enum Output: Equatable, Sendable {
    case pulsed
    case spilled
    case finished(StepResult)
  }

  static let bite = 0.1
  static let push = 0.34
  static let ease = 0.7
  /// The pressure a spill leaves.
  static let afterSpill = 0.3
  static let spillCost = 25
  static let floor = 30

  public static let start = State.blending(Jar())

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .done:
      return (state, [])
    case .blending(var jar):
      switch event {
      case .tick(let dt):
        jar.pressure = max(jar.pressure - ease * max(dt, 0), 0)
        return (.blending(jar), [])
      case .pulse:
        jar.chunks = max(jar.chunks - bite, 0)
        jar.pressure += push
        var outputs: [Output] = [.pulsed]
        if jar.pressure >= 1 {
          jar.spills += 1
          jar.pressure = afterSpill
          outputs.append(.spilled)
        }
        guard jar.chunks <= 1e-9 else { return (.blending(jar), outputs) }
        return (.done(jar, jar.result), outputs + [.finished(jar.result)])
      }
    }
  }
}
