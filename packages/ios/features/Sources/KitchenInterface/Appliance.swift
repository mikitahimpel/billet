/// The kitchen's machines, bought once per pair in the Shop. Raw values are the wire ids
/// (`packages/contracts/domain/src/kitchen.ts`).
public enum Appliance: String, CaseIterable, Hashable, Sendable {
  case stove, blender, mixer, oven

  public var title: String {
    switch self {
    case .stove: "Stove"
    case .blender: "Blender"
    case .mixer: "Stand mixer"
    case .oven: "Oven"
    }
  }

  /// Coins, as `appliancePrices` in the contracts.
  public var price: Int {
    switch self {
    case .stove: 600
    case .blender: 800
    case .mixer: 1200
    case .oven: 1600
    }
  }

  public var blurb: String {
    switch self {
    case .stove: "A two-ring hob with a pan and a pot. Pancakes, eggs and soup."
    case .blender: "Pulse fruit into a smoothie."
    case .mixer: "Whips a cake batter. Bakes with the oven."
    case .oven: "Cookies, fish and cake."
    }
  }
}

/// The tools every kitchen has, owned or not.
public enum KitchenTool: String, CaseIterable, Hashable, Sendable {
  case board, knife, bowl, whisk, plate, glass, pan, pot, spatula, cloche, tray
}
