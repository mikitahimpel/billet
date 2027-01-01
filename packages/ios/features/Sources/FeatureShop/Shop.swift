import Foundation
import Wire

public enum ShopCategory: String, CaseIterable, Identifiable, Sendable {
  /// `room` holds every piece for the room, in its kinds' sections: a dozen pieces fill one shelf,
  /// where four shelves each stood half empty.
  case today, room, inks, notes
  /// The kitchen's appliances; shown only while the `kitchen` flag is on.
  case kitchen

  public var id: Self { self }

  func title(cat: String) -> String {
    switch self {
    case .today: "Today"
    case .room: "Room"
    case .inks: "Inks"
    case .notes: "Notes"
    case .kitchen: "Kitchen"
    }
  }

  var symbol: String {
    switch self {
    case .today: "sparkles"
    case .room: "house.fill"
    case .inks: "paintpalette.fill"
    case .notes: "envelope.fill"
    case .kitchen: "frying.pan.fill"
    }
  }

  /// The chips the Shop shows: Kitchen only while the kitchen is on for the pair.
  static func shown(kitchen: Bool) -> [ShopCategory] {
    allCases.filter { $0 != .kitchen || kitchen }
  }
}

/// A room piece's section on the Room shelf.
enum PieceKind: CaseIterable {
  case furniture, decor, mochi

  func title(cat: String) -> String {
    switch self {
    case .furniture: "Furniture"
    case .decor: "Decor"
    case .mochi: "For \(cat)"
    }
  }
}

public struct ShopItem: Identifiable, Hashable {
  public let id: String
  public let name: String
  public let price: Int
  let kind: PieceKind
  let blurb: String
  /// Mood chip the item nudges when it's in the room, e.g. a toy makes Mochi more curious.
  var mood: String? = nil
  var rarity: ShopRarity = .common
  var isNew = false

  public var thumbnail: String { "Item_\(id)" }
}

/// Pieces that belong together; owning them all earns a coin bonus, collected once.
struct ShopCollection: Identifiable, Hashable {
  let id: String
  let name: String
  let itemIDs: [String]
  let bonus: Int

  func owned(of owned: Set<String>) -> Int { itemIDs.count { owned.contains($0) } }
  func isComplete(_ owned: Set<String>) -> Bool { itemIDs.allSatisfy(owned.contains) }
}

/// Bundled mock catalog. The copy calls the cat by the name given in onboarding, so every list takes `cat`.
public enum Catalog {
  public static func items(cat: String) -> [ShopItem] {
    [
      ShopItem(
        id: "armchair", name: "Cloud Armchair", price: 320, kind: .furniture,
        blurb: "Big enough for two and a cat who insists.", mood: "Rested", rarity: .epic,
        isNew: true),
      ShopItem(
        id: "lamp", name: "Mushroom Lamp", price: 140, kind: .decor,
        blurb: "Warm glow for late-night talks.", mood: "Rested", rarity: .rare),
      ShopItem(
        id: "monstera", name: "Monstera", price: 90, kind: .decor,
        blurb: "Grows a new leaf every week you visit.", rarity: .common),
      ShopItem(
        id: "bookcase", name: "Little Bookcase", price: 260, kind: .furniture,
        blurb: "Room for both your favourite stories.", rarity: .epic),
      ShopItem(
        id: "rug", name: "Woven Rug", price: 180, kind: .furniture,
        blurb: "Soft rings in honey and blush.", rarity: .rare),
      ShopItem(
        id: "yarn", name: "Yarn Ball", price: 60, kind: .mochi,
        blurb: "\(cat)'s favourite thing to unravel.", mood: "Curious", rarity: .common),
      ShopItem(
        id: "mouse", name: "Toy Mouse", price: 45, kind: .mochi,
        blurb: "Squeaks a little. \(cat) pretends not to care.", mood: "Curious", rarity: .common),
      ShopItem(
        id: "tower", name: "Cat Tower", price: 540, kind: .mochi,
        blurb: "Two floors, one nap spot at the very top.", mood: "Happy", rarity: .legendary),
      ShopItem(
        id: "print", name: "Sunset Print", price: 120, kind: .decor,
        blurb: "The sky from your first evening walk.", rarity: .rare),
      ShopItem(
        id: "teatable", name: "Tea Table", price: 210, kind: .furniture,
        blurb: "Two cups, always.", rarity: .rare, isNew: true),
      ShopItem(
        id: "donutbed", name: "Donut Bed", price: 380, kind: .mochi,
        blurb: "Sprinkles included, calories not.", mood: "Rested", rarity: .epic),
      ShopItem(
        id: "lantern", name: "Paper Lantern", price: 150, kind: .decor,
        blurb: "Hangs by the window and hums with light.", rarity: .legendary),
    ]
  }

  private static func bonus(_ id: String) -> Int { EarnAmount.collectionBonus[id] ?? 0 }

  static func collections(cat: String) -> [ShopCollection] {
    [
      ShopCollection(
        id: "cozy-autumn", name: "Cozy Autumn",
        itemIDs: ["lamp", "lantern", "armchair", "rug", "teatable", "print", "monstera"],
        bonus: Self.bonus("cozy-autumn")),
      ShopCollection(
        id: "mochis-corner", name: "\(cat)'s Corner",
        itemIDs: ["yarn", "mouse", "tower", "donutbed"], bonus: Self.bonus("mochis-corner")),
    ]
  }

  public static func item(_ id: String, cat: String) -> ShopItem? {
    items(cat: cat).first { $0.id == id }
  }

  /// A piece's name, the Plus collection's included, for lists of what the pair owns.
  public static func name(_ id: String, cat: String) -> String? {
    item(id, cat: cat)?.name ?? PlusCollection.name(of: id, cat: cat)
  }

  /// The pieces of a kind, for its section of the Room shelf.
  static func items(of kind: PieceKind, cat: String) -> [ShopItem] {
    items(cat: cat).filter { $0.kind == kind }
  }
}
