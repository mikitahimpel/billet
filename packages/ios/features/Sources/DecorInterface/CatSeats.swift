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

  /// How far above a soft, dished seat's surface she rests. A beanbag's top rises about 75 mm from its middle to
  /// its back under her body (`seats` prints the spread), and lying she reaches up the back: at the surface she
  /// sinks 55 to 65 mm into it (`sweep --only beanbag`), this far up 25 to 35 mm, as into a soft seat, and the gap
  /// left under her middle is hidden by her body.
  public static let softRise = 0.045
  /// The seats that give: the beanbags. Firm seats (cushions, beds, crates) seat her on their surface.
  static let soft: Set<String> = ["beanbag", "beanbag-sage", "beanbag-terracotta"]

  /// The armchairs keep the seat they had before surfaces were measured: her spot is the middle of their floor
  /// space facing the back, the cushion is in front of it, and at the cushion's height she sits into the backrest.
  /// On top of the backrest she is at least not inside it. Until each has a measured seat point and heading, a
  /// visit tops out at `legacyShare` of the piece's height and her home on one `legacyHomeLift` above that.
  static let legacy: Set<String> = ["armchair", "armchair-round"]
  static let legacyShare = 0.9
  static let legacyHomeLift = 0.05

  /// Whether she climbs onto the piece to sit or lie there.
  public static func sitsOn(_ item: DecorItem) -> Bool {
    switch item.cat {
    case .sofa, .windowSeat, .catBed, .crate: true
    case .post, nil: false
    }
  }

  /// The surface under her seat point, nil for a piece she does not sit on or that is not measured.
  public static func surface(of item: String) -> Double? { surfaces[item] }

  /// How far above its surface she rests on `item`: `softRise` on a soft seat, 0 on a firm one.
  public static func rise(on item: String) -> Double { soft.contains(item) ? softRise : 0 }

  /// Her origin's height above the floor's top when she visits `item`, nil for a piece she does not sit on.
  public static func seat(on item: DecorItem) -> Double? {
    guard sitsOn(item) else { return nil }
    if legacy.contains(item.id) { return item.height * legacyShare }
    guard let surface = surfaces[item.id] else { return nil }
    return surface + rise(on: item.id) + gap
  }

  /// Her origin's height above the floor's top when `item` is her home, nil for a piece she does not sit on.
  public static func home(on item: DecorItem) -> Double? {
    guard let seat = seat(on: item) else { return nil }
    return legacy.contains(item.id) ? seat + legacyHomeLift : seat
  }
}
