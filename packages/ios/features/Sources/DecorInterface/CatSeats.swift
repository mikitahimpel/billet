import Foundation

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
    "armchair-round": 0.1627,
    "beanbag": 0.121,
    "beanbag-sage": 0.118,
    "beanbag-terracotta": 0.125,
    "box": 0.020,
    "catbed": 0.035,
    "donutbed": 0.055,
    "tunnel": 0.211,
    "windowseat": 0.142,
  ]

  /// Where on an unturned sofa or window seat her seated body goes and which way she faces: metres from the middle
  /// of its floor space, and her heading as the walker turns her (0 faces -z). The cushion is seldom in the middle
  /// (a back or arms take the rest), and facing the open side keeps her out of them. Read off each model by
  /// `tools/cat-motion/run.sh seats`.
  static let points: [String: (x: Double, z: Double, heading: Double)] = [
    "armchair": (-0.005, 0.053, .pi),
    "armchair-round": (0.071, -0.001, -.pi / 2),
    "beanbag": (0.077, 0.001, -.pi / 2),
    "beanbag-sage": (0.078, -0.001, -.pi / 2),
    "beanbag-terracotta": (0.077, 0.008, -.pi / 2),
    "windowseat": (-0.065, 0.056, .pi),
  ]

  /// The seat point and heading on unturned `item`, nil for a piece without one.
  public static func point(of item: String) -> (x: Double, z: Double, heading: Double)? {
    points[item]
  }

  /// Whether `item` has a seat point and heading of its own: the sofas and window seats. Beds and crates are round
  /// or square about their middle.
  public static func turns(_ item: DecorItem) -> Bool {
    switch item.cat {
    case .sofa, .windowSeat: true
    case .catBed, .crate, .post, nil: false
    }
  }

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

  /// A sofa or window seat with no free floor in front of its open side keeps the seat she had before seat points
  /// were measured: the middle of its floor space, facing the room's way. From behind or beside it her jump onto
  /// the seat point passes through the back (60 mm into a beanbag's, `sweep`); onto the middle it does not. There a
  /// beanbag seats her `middleRise` above the median top round the middle, as lying she reaches up its back, and an
  /// armchair at `middleShare` of its height, on top of the back rather than in it, `middleHomeLift` higher as her
  /// home. Measured round the middle by `seats` before the seat points, not checked by it now.
  static let middleSurfaces: [String: Double] = [
    "beanbag": 0.117,
    "beanbag-sage": 0.114,
    "beanbag-terracotta": 0.121,
    "windowseat": 0.150,
  ]
  static let middleRise = 0.045
  static let soft: Set<String> = ["beanbag", "beanbag-sage", "beanbag-terracotta"]
  static let armchairs: Set<String> = ["armchair", "armchair-round"]
  static let middleShare = 0.9
  static let middleHomeLift = 0.05

  /// Her origin's height above the floor's top on `item` when she sits at the middle of its floor space.
  public static func middleSeat(on item: DecorItem) -> Double? {
    guard turns(item) else { return seat(on: item) }
    if armchairs.contains(item.id) { return item.height * middleShare }
    guard let surface = middleSurfaces[item.id] else { return nil }
    let rise = soft.contains(item.id) ? middleRise : 0
    return surface + rise + gap
  }

  /// Her origin's height above the floor's top at the middle of `item` as her home.
  public static func middleHome(on item: DecorItem) -> Double? {
    guard let seat = middleSeat(on: item) else { return nil }
    return armchairs.contains(item.id) ? seat + middleHomeLift : seat
  }

  /// Where her seated body goes on `item` standing at `placement` with its floor space's middle at `middle`, and
  /// her heading there: the seat point turned with the piece, as the room turns its model; the middle and no
  /// heading for a piece without one.
  public static func spot(
    on item: DecorItem, at placement: Placement, middle: Occupancy.Point
  ) -> (point: Occupancy.Point, heading: Double?) {
    guard let point = points[item.id] else { return (middle, nil) }
    let c = cos(placement.angle)
    let s = sin(placement.angle)
    let turned = (x: point.x * c + point.z * s, z: -point.x * s + point.z * c)
    return ((middle.x + turned.x, middle.z + turned.z), point.heading + placement.angle)
  }
}
