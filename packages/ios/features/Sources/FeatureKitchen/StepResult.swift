import KitchenInterface

/// How one step of a recipe went: 0...100, and whether the food burnt (heat steps only).
public struct StepResult: Equatable, Sendable {
  public let score: Int
  public let burnt: Bool
  /// The plate step's last touch.
  public let garnish: Garnish?

  public init(score: Int, burnt: Bool = false, garnish: Garnish? = nil) {
    self.score = min(max(score, 0), 100)
    self.burnt = burnt
    self.garnish = garnish
  }

  public static let burntFood = StepResult(score: 0, burnt: true)
}

/// A brown bar's score: best in the golden window, falling off before it and after it. Shared by
/// the fry and bake steps, whose bars rise from 0 (raw) past 1 (burnt).
public enum GoldenWindow {
  public static let start = 0.6
  public static let end = 0.85
  public static let burns = 1.0
  /// Under this the food is still raw: no points.
  public static let raw = 0.2
  static let edgeScore = 70.0
  static let lateScore = 20.0

  public static func score(_ brown: Double) -> Int {
    Int(points(brown).rounded())
  }

  private static func points(_ brown: Double) -> Double {
    let middle = (start + end) / 2
    if brown < raw { return 0 }
    if brown < start { return (brown - raw) / (start - raw) * edgeScore }
    if brown <= end {
      let off = abs(brown - middle) / (middle - start)
      return 100 - off * (100 - edgeScore)
    }
    let late = min((brown - end) / (burns - end), 1)
    return edgeScore - late * (edgeScore - lateScore)
  }
}
