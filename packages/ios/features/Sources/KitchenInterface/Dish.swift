/// A finished dish: what it is and how it went. It travels as the move `place [recipe, stars,
/// burnt, garnish]` on the kitchen's table round.
public struct Dish: Equatable, Hashable, Sendable {
  public let recipe: Recipe
  /// 1...3.
  public let stars: Int
  public let burnt: Bool
  public let garnish: Garnish

  public init(recipe: Recipe, stars: Int, burnt: Bool, garnish: Garnish) {
    self.recipe = recipe
    self.stars = min(max(stars, 1), 3)
    self.burnt = burnt
    self.garnish = garnish
  }

  /// Stars from the steps' scores (0...100 each): 3 at a mean of 80, 2 at 50, else 1.
  public static func stars(for scores: [Int]) -> Int {
    guard !scores.isEmpty else { return 1 }
    let mean = scores.reduce(0, +) / scores.count
    if mean >= threeStars { return 3 }
    if mean >= twoStars { return 2 }
    return 1
  }

  static let threeStars = 80
  static let twoStars = 50

  public var args: [Int] { [recipe.rawValue, stars, burnt ? 1 : 0, garnish.rawValue] }

  /// Nil for a move that names a recipe or garnish this build does not know.
  public init?(args: [Int]) {
    guard args.count == 4, let recipe = Recipe(rawValue: args[0]),
      let garnish = Garnish(rawValue: args[3])
    else { return nil }
    self.init(recipe: recipe, stars: args[1], burnt: args[2] == 1, garnish: garnish)
  }
}

/// The last touch on the plate.
public enum Garnish: Int, CaseIterable, Hashable, Sendable {
  case none = 0
  case herb = 1
  case heart = 2
  case sprinkles = 3

  public var title: String {
    switch self {
    case .none: "Nothing"
    case .herb: "A sprig"
    case .heart: "A heart"
    case .sprinkles: "Sprinkles"
    }
  }
}

/// What the receiver says back, `set [n, reaction]`.
public enum DishReaction: Int, CaseIterable, Hashable, Sendable {
  case yum = 0
  case heart = 1
  case haha = 2

  public var title: String {
    switch self {
    case .yum: "Yum"
    case .heart: "Heart"
    case .haha: "Haha"
    }
  }
}
