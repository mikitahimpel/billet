import Foundation
import Payments

/// The Plus collection as the app shows it: pieces only a parcel brings, each in one or more
/// colours. Which pieces and colours there are comes from `PlusCatalog.collection`, the server's
/// list; this adds their names and lines.
public struct PlusCollectionPiece: Identifiable, Hashable, Sendable {
  public struct Colour: Identifiable, Hashable, Sendable {
    /// The room item id this colour is.
    public let id: String
    public let name: String
  }

  public let id: String
  public let name: String
  public let blurb: String
  public let colours: [Colour]

  /// The colour shown first.
  public var first: Colour { colours[0] }

  public func colour(_ id: String) -> Colour? { colours.first { $0.id == id } }
}

public enum PlusCollection {
  /// In the server's order. A piece the app has no words for yet is left out, so a newer server
  /// never shows a blank card.
  public static func pieces(cat: String, catalog: PlusCatalog = .standard) -> [PlusCollectionPiece]
  {
    catalog.collection.compactMap { entry in
      guard let words = words(entry.piece, cat: cat), !entry.colours.isEmpty else { return nil }
      let colours = entry.colours.map { id in
        PlusCollectionPiece.Colour(id: id, name: colourName(id))
      }
      return PlusCollectionPiece(
        id: entry.piece, name: words.name, blurb: words.blurb, colours: colours)
    }
  }

  /// The piece and colour a room item id is, such as "Sage bean bag".
  public static func name(of itemID: String, cat: String) -> String? {
    for piece in pieces(cat: cat) {
      guard let colour = piece.colour(itemID) else { continue }
      return piece.colours.count == 1 ? piece.name : "\(colour.name) \(piece.name.lowercased())"
    }
    return nil
  }

  public static func contains(_ itemID: String) -> Bool {
    PlusCatalog.standard.collection.contains { $0.colours.contains(itemID) }
  }

  private static func words(_ piece: String, cat: String) -> (name: String, blurb: String)? {
    switch piece {
    case "beanbag": ("Bean bag", "Sinks just right for two, and \(cat) takes the middle.")
    case "floorcushion": ("Floor cushion", "A soft square for slow evenings on the floor.")
    case "recordplayer": ("Record player", "Your song, on a loop.")
    case "fishtank": ("Fishbowl", "One goldfish, watched very closely by \(cat).")
    case "globe": ("Desk globe", "Spin it, point, and that's the next trip.")
    case "guitar": ("Guitar", "For the songs you only play for each other.")
    default: nil
    }
  }

  private static func colourName(_ itemID: String) -> String {
    if itemID.hasSuffix("-sage") { return "Sage" }
    if itemID.hasSuffix("-terracotta") { return "Terracotta" }
    return "Honey"
  }
}
