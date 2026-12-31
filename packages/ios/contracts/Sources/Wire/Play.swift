/// A game in the chest that is part of Ourio Plus (docs/games-in-room.md#ourio-plus).
/// `PlayResponse` leaves out a game this build does not know.
public enum PlayGame: String, Codable, Hashable, Sendable, CaseIterable {
  case sudoku, shelf, keys, checkers, mischief, story
}

/// `free`: Plus can't be bought here, so nothing is locked and no Plus word shows. `freeGameLeft`:
/// the pair's free game of this one is not used. `plus`: the pair has Plus. `locked`: a new game
/// needs Plus. A game going on always goes on, whatever its access.
public enum PlayAccess: String, Codable, Hashable, Sendable {
  case free
  case freeGameLeft
  case plus
  case locked
}

/// As the quiz's: the pair has Plus, may buy it, or can't see it at all.
public enum PlayPlus: String, Codable, Hashable, Sendable {
  case active
  case offered
  case closed
}

public struct PlayGameAccess: Codable, Hashable, Sendable {
  public let game: PlayGame
  public let access: PlayAccess

  public init(game: PlayGame, access: PlayAccess) {
    self.game = game
    self.access = access
  }
}

/// A kitchen recipe's access. `free`: anyone cooks it. `plus`: it is part of Plus and the pair has
/// Plus. `locked`: it is part of Plus, Plus is offered and the pair has none.
public enum KitchenAccess: String, Codable, Hashable, Sendable {
  case free
  case plus
  case locked
}

/// An appliance's access. `owned`: bought, the pair's for good. `plus`: Plus brings it. `buyable`:
/// neither; it is sold for coins. Never locked.
public enum ApplianceAccess: String, Codable, Hashable, Sendable {
  case owned
  case plus
  case buyable
}

/// A recipe by its id in the book (`Recipe` in KitchenInterface, 0–9).
public struct PlayRecipeAccess: Codable, Hashable, Sendable {
  public let recipe: Int
  public let access: KitchenAccess

  public init(recipe: Int, access: KitchenAccess) {
    self.recipe = recipe
    self.access = access
  }
}

public struct PlayApplianceAccess: Codable, Hashable, Sendable {
  public let appliance: ApplianceId
  public let access: ApplianceAccess

  public init(appliance: ApplianceId, access: ApplianceAccess) {
    self.appliance = appliance
    self.access = access
  }
}

/// The kitchen's recipes and appliances with their access. A recipe the server did not list is
/// free; an appliance it did not list is for sale.
public struct PlayKitchen: Codable, Hashable, Sendable {
  public let recipes: [PlayRecipeAccess]
  public let appliances: [PlayApplianceAccess]

  public init(recipes: [PlayRecipeAccess], appliances: [PlayApplianceAccess]) {
    self.recipes = recipes
    self.appliances = appliances
  }

  private enum CodingKeys: String, CodingKey {
    case recipes, appliances
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    recipes = try container.decodeLossyArray(PlayRecipeAccess.self, forKey: .recipes)
    appliances = try container.decodeLossyArray(PlayApplianceAccess.self, forKey: .appliances)
  }

  public func access(ofRecipe recipe: Int) -> KitchenAccess {
    recipes.first { $0.recipe == recipe }?.access ?? .free
  }

  public func access(ofAppliance appliance: String) -> ApplianceAccess {
    appliances.first { $0.appliance.rawValue == appliance }?.access ?? .buyable
  }
}

/// `GET /v1/play`: every Plus game of the chest with its access for the pair, and the kitchen's.
public struct PlayResponse: Codable, Hashable, Sendable {
  public let plus: PlayPlus
  public let games: [PlayGameAccess]
  /// Absent from a server before the kitchen's Plus items: every one is free then.
  public let kitchen: PlayKitchen?

  public init(plus: PlayPlus, games: [PlayGameAccess], kitchen: PlayKitchen? = nil) {
    self.plus = plus
    self.games = games
    self.kitchen = kitchen
  }

  private enum CodingKeys: String, CodingKey {
    case plus, games, kitchen
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plus = try container.decode(PlayPlus.self, forKey: .plus)
    games = try container.decodeLossyArray(PlayGameAccess.self, forKey: .games)
    kitchen = try container.decodeIfPresent(PlayKitchen.self, forKey: .kitchen)
  }

  /// The access of `game`; a game the server did not list is open, as with the place off.
  public func access(of game: PlayGame) -> PlayAccess {
    games.first { $0.game == game }?.access ?? .free
  }
}
