/// The kitchen's Plus, as the server last said (`kitchen` in `GET /v1/play`): the recipes that
/// need Plus the pair has not, and the appliances Plus brings the pair now. Empty until it has
/// answered, and wherever Plus can't be had: then only what the pair bought cooks.
public struct KitchenGate: Equatable, Sendable {
  public var lockedRecipes: Set<Recipe>
  /// With Plus (trial, active, ending, grace) every appliance; none once it ends.
  public var plusAppliances: Set<Appliance>

  public init(lockedRecipes: Set<Recipe> = [], plusAppliances: Set<Appliance> = []) {
    self.lockedRecipes = lockedRecipes
    self.plusAppliances = plusAppliances
  }

  /// What the pair cooks with: what it bought, and what Plus brings while it lasts.
  public func usable(owned: Set<Appliance>) -> Set<Appliance> {
    owned.union(plusAppliances)
  }
}

/// What a recipe's card in the book offers.
public enum RecipeCard: Equatable, Sendable {
  case cook
  /// The pair lacks these appliances, bought or brought by Plus: the card opens the Shop's kitchen.
  case needs(Set<Appliance>)
  /// Part of Plus, which the pair has not: the card opens the locked page, whatever it owns.
  case plus

  public init(_ recipe: Recipe, owned: Set<Appliance>, gate: KitchenGate) {
    let usable = gate.usable(owned: owned)
    if gate.lockedRecipes.contains(recipe) {
      self = .plus
    } else if recipe.canCook(with: usable) {
      self = .cook
    } else {
      self = .needs(recipe.needs.subtracting(usable))
    }
  }
}

/// What an appliance's card on the Shop's shelf offers.
public enum ApplianceCard: Equatable, Sendable {
  /// The pair bought it: it stays theirs whatever Plus does.
  case owned
  /// Plus brings it, so it cooks without buying.
  case plus
  /// For sale for coins, and Plus would bring it.
  case buy

  public init(_ appliance: Appliance, owned: Bool, gate: KitchenGate) {
    if owned {
      self = .owned
    } else if gate.plusAppliances.contains(appliance) {
      self = .plus
    } else {
      self = .buy
    }
  }
}
