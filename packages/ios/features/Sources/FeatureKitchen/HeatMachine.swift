import BilletKit

/// Fry and bake: a brown bar rises while the food cooks. In the pan it browns at one pace on the
/// heat; a flick tosses it at the moment the bar shows, and the pan catches it as it comes down:
/// the side's score is the toss's, less a little for a landing off the middle. The second side
/// runs the same way. Baking browns at its own pace and pulling the door open ends it. Either way
/// the golden window scores best, and a bar that reaches the top burns.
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
    /// Scores of the sides done.
    public internal(set) var sides: [Int] = []
    /// The toss's score while the food is in the air; it browns no further there.
    public internal(set) var tossed: Int?

    init(kind: Kind) { self.kind = kind }

    public var sideCount: Int {
      switch kind {
      case .fry(let sides): max(sides, 1)
      case .bake: 1
      }
    }

    public var inWindow: Bool { brown >= GoldenWindow.start && brown <= GoldenWindow.end }

    public var airborne: Bool { tossed != nil }

    var rate: Double {
      switch kind {
      case .fry: airborne ? 0 : HeatMachine.fryRate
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
    /// The flick that tosses the pan's food, or the oven's door pulled open.
    case turned
    /// The tossed food came down, `off` 0 in the pan's middle ... 1 on its rim.
    case landed(off: Double)
  }

  public enum Output: Equatable, Sendable {
    /// In the air, with the score the toss made.
    case tossed(score: Int)
    /// A side done: caught, or the oven opened.
    case flipped(score: Int)
    case burnt
    case finished(StepResult)
  }

  /// Brown a second, in the pan and in the oven.
  static let fryRate = 0.12
  static let bakeRate = 0.11
  /// Points a landing on the rim costs against one in the middle; it never falls out.
  static let catchCost = 20.0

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
      case .turned:
        return turn(pan)
      case .landed(let off):
        return land(pan, off: off)
      }
    }
  }

  private static func turn(_ before: Pan) -> (State, [Output]) {
    var pan = before
    let score = GoldenWindow.score(pan.brown)
    switch pan.kind {
    case .fry:
      guard !pan.airborne else { return (.cooking(pan), []) }
      pan.tossed = score
      return (.cooking(pan), [.tossed(score: score)])
    case .bake:
      return side(pan, score: score)
    }
  }

  private static func land(_ before: Pan, off: Double) -> (State, [Output]) {
    var pan = before
    guard let tossed = pan.tossed else { return (.cooking(pan), []) }
    pan.tossed = nil
    let landing = catchCost * min(max(off, 0), 1)
    return side(pan, score: max(tossed - Int(landing.rounded()), 0))
  }

  private static func side(_ before: Pan, score: Int) -> (State, [Output]) {
    var pan = before
    pan.sides.append(score)
    pan.brown = 0
    var outputs: [Output] = [.flipped(score: score)]
    guard pan.sides.count >= pan.sideCount else { return (.cooking(pan), outputs) }
    let result = StepResult(score: pan.sides.reduce(0, +) / pan.sides.count)
    outputs.append(.finished(result))
    return (.done(pan, result), outputs)
  }
}
