import BilletKit

/// Fry and bake: a brown bar rises while the food cooks. Frying browns while the finger holds the
/// pan on the heat and barely at all off it; a swipe up flips at the moment the bar shows, and the
/// second side runs the same way. Baking browns on its own at one pace and a tap opens the door.
/// Either way the golden window scores best, and a bar that reaches the top burns.
public enum HeatMachine: Machine {
  public enum Kind: Equatable, Sendable {
    /// `sides`: a pancake has two, an egg one.
    case fry(sides: Int)
    case bake
  }

  public struct Pan: Equatable, Sendable {
    public let kind: Kind
    /// 0 raw ... 1 burnt, this side.
    public internal(set) var brown = 0.0
    public internal(set) var holding = false
    /// Scores of the sides done.
    public internal(set) var sides: [Int] = []

    init(kind: Kind) { self.kind = kind }

    public var sideCount: Int {
      switch kind {
      case .fry(let sides): max(sides, 1)
      case .bake: 1
      }
    }

    public var inWindow: Bool { brown >= GoldenWindow.start && brown <= GoldenWindow.end }

    var rate: Double {
      switch kind {
      case .fry: holding ? HeatMachine.fryOn : HeatMachine.fryOff
      case .bake: HeatMachine.bakeRate
      }
    }
  }

  public enum State: Equatable, Sendable {
    case cooking(Pan)
    case done(Pan, StepResult)
  }

  public enum Event: Equatable, Sendable {
    case tick(Double)
    case held
    case released
    /// The swipe up of a pan, or the tap on the oven's door.
    case turned
  }

  public enum Output: Equatable, Sendable {
    case flipped(score: Int)
    case burnt
    case finished(StepResult)
  }

  /// Brown a second: on the heat, off it, and in the oven.
  static let fryOn = 0.2
  static let fryOff = 0.004
  static let bakeRate = 0.11

  public static func start(_ kind: Kind) -> State { .cooking(Pan(kind: kind)) }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .done:
      return (state, [])
    case .cooking(var pan):
      switch event {
      case .tick(let dt):
        pan.brown += pan.rate * max(dt, 0)
        guard pan.brown >= GoldenWindow.burns else { return (.cooking(pan), []) }
        return (.done(pan, .burntFood), [.burnt, .finished(.burntFood)])
      case .held:
        pan.holding = true
        return (.cooking(pan), [])
      case .released:
        pan.holding = false
        return (.cooking(pan), [])
      case .turned:
        return turn(pan)
      }
    }
  }

  private static func turn(_ before: Pan) -> (State, [Output]) {
    var pan = before
    let score = GoldenWindow.score(pan.brown)
    pan.sides.append(score)
    pan.brown = 0
    var outputs: [Output] = [.flipped(score: score)]
    guard pan.sides.count >= pan.sideCount else { return (.cooking(pan), outputs) }
    let result = StepResult(score: pan.sides.reduce(0, +) / pan.sides.count)
    outputs.append(.finished(result))
    return (.done(pan, result), outputs)
  }
}
