/// Why the kitchen corner opens: to cook a recipe, or to taste a dish the partner sent.
public enum KitchenVisit: Equatable, Sendable {
  case cook(Recipe)
  /// `n` is the dish's move on the table; `from` the partner's name.
  case taste(Dish, n: Int, from: String)
}

/// What the room is told for a visit: the visit, what stands in the kitchen and who a dish goes to.
public struct KitchenOrder: Equatable, Sendable {
  public let visit: KitchenVisit
  public let owned: Set<Appliance>
  /// Nil without a partner: a finished dish can only be kept.
  public let partner: String?

  public init(visit: KitchenVisit, owned: Set<Appliance>, partner: String?) {
    self.visit = visit
    self.owned = owned
    self.partner = partner
  }
}

/// What happened to a dish in the kitchen corner, for the shell to send or keep.
public enum KitchenEvent: Equatable, Sendable {
  case served(Dish)
  case kept(Dish)
  case tasted(n: Int, DishReaction)
}
