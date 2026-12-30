/// The recipes and appliances that need Ourio Plus for this pair, as the server last said
/// (`kitchen` in `GET /v1/play`). Empty until it has answered, and wherever Plus can't be bought:
/// the server still refuses an appliance it does not sell, so the phone never unlocks by guessing.
public struct KitchenGate: Equatable, Sendable {
  public var lockedRecipes: Set<Recipe>
  public var lockedAppliances: Set<Appliance>

  public init(lockedRecipes: Set<Recipe> = [], lockedAppliances: Set<Appliance> = []) {
    self.lockedRecipes = lockedRecipes
    self.lockedAppliances = lockedAppliances
  }
}

/// What a recipe's card in the book offers.
public enum RecipeCard: Equatable, Sendable {
  case cook
  /// The pair lacks these appliances: the card opens the Shop's kitchen.
  case needs(Set<Appliance>)
  /// Part of Plus, which the pair has not: the card opens the locked page, whatever it owns.
  case plus

  public init(_ recipe: Recipe, owned: Set<Appliance>, gate: KitchenGate) {
    if gate.lockedRecipes.contains(recipe) {
      self = .plus
    } else if recipe.canCook(with: owned) {
      self = .cook
    } else {
      self = .needs(recipe.needs.subtracting(owned))
    }
  }
}

/// What an appliance's card on the Shop's shelf offers.
public enum ApplianceCard: Equatable, Sendable {
  /// The pair has it, bought before it became part of Plus or not: it stays theirs.
  case owned
  case buy
  /// Part of Plus, which the pair has not: the card opens the locked page instead of a price.
  case plus

  public init(_ appliance: Appliance, owned: Bool, gate: KitchenGate) {
    if owned {
      self = .owned
    } else if gate.lockedAppliances.contains(appliance) {
      self = .plus
    } else {
      self = .buy
    }
  }
}
