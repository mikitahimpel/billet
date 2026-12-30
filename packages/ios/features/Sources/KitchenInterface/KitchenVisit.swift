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
  /// Ourio Plus is offered and the pair has none: the cook's result offers it, quietly.
  public let plusOffered: Bool

  public init(
    visit: KitchenVisit, owned: Set<Appliance>, partner: String?, plusOffered: Bool = false
  ) {
    self.visit = visit
    self.owned = owned
    self.partner = partner
    self.plusOffered = plusOffered
  }
}

/// What happened to a dish in the kitchen corner, for the shell to send or keep.
public enum KitchenEvent: Equatable, Sendable {
  case served(Dish)
  /// The served dish could not go; try what waits on the table again.
  case resend
  case kept(Dish)
  case tasted(n: Int, DishReaction)
  /// The cook tapped the result's Plus line: the shell opens the Plus sheet at the place `kitchen`.
  case plusAsked
}

/// What the table made of a served dish, told back to the kitchen corner.
public enum KitchenReply: Equatable, Sendable {
  /// The room kept it: the partner is told.
  case delivered(Dish)
  /// It could not go now; it waits on this phone and goes when the room answers again.
  case stalled
}
