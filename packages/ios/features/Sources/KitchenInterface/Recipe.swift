/// One minigame per technique (docs/kitchen-cooking.md, "The minigames").
public enum Technique: String, CaseIterable, Hashable, Sendable {
  case chop, whisk, fry, stir, bake, mix, blend, plate

  public var title: String {
    switch self {
    case .chop: "Chop"
    case .whisk: "Whisk"
    case .fry: "Fry and flip"
    case .stir: "Stir"
    case .bake: "Bake"
    case .mix: "Mix"
    case .blend: "Blend"
    case .plate: "Plate"
    }
  }

  /// The machine the step is played on, if any.
  public var appliance: Appliance? {
    switch self {
    case .fry, .stir: .stove
    case .bake: .oven
    case .mix: .mixer
    case .blend: .blender
    case .chop, .whisk, .plate: nil
    }
  }

  /// A step over heat, which can burn.
  public var heats: Bool {
    switch self {
    case .fry, .stir, .bake: true
    case .chop, .whisk, .mix, .blend, .plate: false
    }
  }

  /// The look a food takes once the step is done well.
  public var result: FoodState {
    switch self {
    case .chop, .whisk, .mix, .blend: .chopped
    case .fry, .stir, .bake: .cooked
    case .plate: .plated
    }
  }
}

public struct RecipeStep: Equatable, Hashable, Sendable {
  public let technique: Technique
  /// What the step works on, in the order it takes them.
  public let foods: [Food]

  public init(_ technique: Technique, _ foods: [Food]) {
    self.technique = technique
    self.foods = foods
  }
}

/// The recipes, by the id a dish carries on the wire (`place [recipe, ...]`). Never renumber.
public enum Recipe: Int, CaseIterable, Hashable, Sendable {
  case salad = 0
  case fruitCup = 1
  case sandwich = 2
  case pancakes = 3
  case eggOnToast = 4
  case soup = 5
  case cookies = 6
  case fishAndPotatoes = 7
  case cake = 8
  case smoothie = 9

  public var title: String {
    switch self {
    case .salad: "Garden salad"
    case .fruitCup: "Fruit cup"
    case .sandwich: "Cheese sandwich"
    case .pancakes: "Pancakes"
    case .eggOnToast: "Egg on toast"
    case .soup: "Tomato soup"
    case .cookies: "Cookies"
    case .fishAndPotatoes: "Fish and potatoes"
    case .cake: "Strawberry cake"
    case .smoothie: "Smoothie"
    }
  }

  public var steps: [RecipeStep] {
    switch self {
    case .salad:
      [.init(.chop, [.tomato]), .init(.chop, [.cucumber]), .init(.plate, [.tomato, .cucumber])]
    case .fruitCup:
      [
        .init(.chop, [.strawberry]), .init(.chop, [.banana]),
        .init(.plate, [.strawberry, .banana]),
      ]
    case .sandwich:
      [
        .init(.chop, [.tomato]), .init(.chop, [.cheese]),
        .init(.plate, [.bread, .cheese, .tomato]),
      ]
    case .pancakes:
      [.init(.whisk, [.batter]), .init(.fry, [.batter]), .init(.plate, [.batter, .strawberry])]
    case .eggOnToast:
      [.init(.fry, [.egg]), .init(.plate, [.bread, .egg])]
    case .soup:
      [
        .init(.chop, [.tomato]), .init(.chop, [.carrot]), .init(.stir, [.tomato, .carrot]),
        .init(.plate, [.tomato, .carrot]),
      ]
    case .cookies:
      [.init(.whisk, [.dough]), .init(.bake, [.dough]), .init(.plate, [.dough])]
    case .fishAndPotatoes:
      [
        .init(.chop, [.potato]), .init(.bake, [.fish, .potato]),
        .init(.plate, [.fish, .potato]),
      ]
    case .cake:
      [
        .init(.mix, [.batter, .egg, .strawberry]), .init(.bake, [.batter]),
        .init(.plate, [.batter, .strawberry]),
      ]
    case .smoothie:
      [
        .init(.chop, [.banana]), .init(.chop, [.strawberry]),
        .init(.blend, [.banana, .strawberry]), .init(.plate, [.banana, .strawberry]),
      ]
    }
  }

  /// Every appliance a step is played on.
  public var needs: Set<Appliance> { Set(steps.compactMap(\.technique.appliance)) }

  /// The foods on the plate.
  public var foods: [Food] { steps.last?.foods ?? [] }

  /// What the cat makes of it: the most tempting of its foods.
  public var smell: FoodSmell {
    let smells = foods.map(\.smell)
    if smells.contains(.tempting) { return .tempting }
    if smells.contains(.sweet) { return .sweet }
    return .plain
  }

  /// Served in a glass instead of on a plate.
  public var inGlass: Bool { self == .smoothie }

  /// Served in a bowl.
  public var inBowl: Bool { self == .soup || self == .fruitCup }

  public func canCook(with owned: Set<Appliance>) -> Bool { needs.isSubset(of: owned) }

  /// The recipe book's order: what needs nothing first, then by the dearest appliance needed.
  public static var book: [Recipe] {
    allCases.sorted { a, b in
      let costA = a.needs.map(\.price).reduce(0, +)
      let costB = b.needs.map(\.price).reduce(0, +)
      return costA == costB ? a.rawValue < b.rawValue : costA < costB
    }
  }
}
