/// What goes into a dish. Raw values are stable: a dish on the wire names its recipe, and a
/// recipe names its foods by these.
public enum Food: String, CaseIterable, Hashable, Sendable {
  case tomato, cucumber, carrot, potato, strawberry, banana
  case bread, cheese, egg, fish, batter, dough

  public var title: String {
    switch self {
    case .tomato: "Tomato"
    case .cucumber: "Cucumber"
    case .carrot: "Carrot"
    case .potato: "Potato"
    case .strawberry: "Strawberry"
    case .banana: "Banana"
    case .bread: "Bread"
    case .cheese: "Cheese"
    case .egg: "Egg"
    case .fish: "Fish"
    case .batter: "Batter"
    case .dough: "Dough"
    }
  }

  /// What the cat makes of a dish with it in (docs/kitchen-cooking.md, "What the cat does").
  public var smell: FoodSmell {
    switch self {
    case .fish, .egg, .cheese: .tempting
    case .strawberry, .banana, .batter, .dough: .sweet
    case .tomato, .cucumber, .carrot, .potato, .bread: .plain
    }
  }
}

public enum FoodSmell: Equatable, Sendable {
  case tempting, sweet, plain
}

/// Every food has each of these looks; a recipe's steps move it along.
public enum FoodState: String, CaseIterable, Hashable, Sendable {
  case raw, chopped, cooked, burnt, plated
}
