import BilletKit

/// Blend: holding the button runs the motor, which breaks the chunks down and builds pressure
/// under the lid; letting go eases it. Run it in bursts and the jar turns smooth; hold on too long
/// and the lid lifts and spills.
public enum BlendMachine: Machine {
  public struct Jar: Equatable, Sendable {
    /// 1 whole ... 0 smooth.
    public internal(set) var chunks = 1.0
    /// 0...1; at 1 the lid lifts.
    public internal(set) var pressure = 0.0
    public internal(set) var spills = 0
    public internal(set) var running = false

    /// Past this the lid shakes: the warning before it lifts.
    public var wobbling: Bool { pressure >= BlendMachine.wobble }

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
    case pressed
    case released
  }

  public enum Output: Equatable, Sendable {
    case spilled
    case finished(StepResult)
  }

  /// Chunks broken down and pressure built a second of running; pressure eased a second at rest.
  static let bite = 0.2
  static let push = 0.34
  static let ease = 0.6
  static let wobble = 0.7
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
      case .pressed:
        jar.running = true
        return (.blending(jar), [])
      case .released:
        jar.running = false
        return (.blending(jar), [])
      case .tick(let dt):
        return run(jar, max(dt, 0))
      }
    }
  }

  private static func run(_ before: Jar, _ dt: Double) -> (State, [Output]) {
    var jar = before
    guard jar.running else {
      jar.pressure = max(jar.pressure - ease * dt, 0)
      return (.blending(jar), [])
    }
    jar.chunks = max(jar.chunks - bite * dt, 0)
    jar.pressure += push * dt
    var outputs: [Output] = []
    if jar.pressure >= 1 {
      jar.spills += 1
      jar.pressure = afterSpill
      outputs.append(.spilled)
    }
    guard jar.chunks <= 1e-9 else { return (.blending(jar), outputs) }
    jar.running = false
    return (.done(jar, jar.result), outputs + [.finished(jar.result)])
  }
}
