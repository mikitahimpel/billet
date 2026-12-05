/// How high the surface she sits and lies on is, piece by piece: the median top under her body round her seat point
/// (the middle of the piece's floor space) on its model, in metres above the floor's top. Measured with
/// `tools/cat-motion/run.sh seats`, which also fails when a value here no longer matches its model. Her bodies all
/// rest at their origin's height, so her origin goes `gap` above the surface, as it does on the floor.
public enum CatSeats {
  /// How far above a surface her origin stands, on the floor (its top is at 0.014, her origin at 0.023) and on
  /// every seat alike.
  public static let gap = 0.009
  /// How far a value here may be from its model before `seats` fails: under what shows at Home's zoom.
  public static let tolerance = 0.004

  /// Read off each model by `tools/cat-motion/run.sh seats`.
  static let surfaces: [String: Double] = [
    "armchair": 0.172,
    "armchair-round": 0.161,
    "beanbag": 0.117,
    "beanbag-sage": 0.114,
    "beanbag-terracotta": 0.121,
    "box": 0.020,
    "catbed": 0.035,
    "donutbed": 0.055,
    "tunnel": 0.211,
    "windowseat": 0.150,
  ]

  /// Whether she climbs onto the piece to sit or lie there.
  public static func sitsOn(_ item: DecorItem) -> Bool {
    switch item.cat {
    case .sofa, .windowSeat, .catBed, .crate: true
    case .post, nil: false
    }
  }

  /// The surface under her seat point, nil for a piece she does not sit on or that is not measured.
  public static func surface(of item: String) -> Double? { surfaces[item] }

  /// Her origin's height above the floor's top on `item`, nil for a piece she does not sit on.
  public static func seat(on item: DecorItem) -> Double? {
    guard sitsOn(item), let surface = surfaces[item.id] else { return nil }
    return surface + gap
  }
}
