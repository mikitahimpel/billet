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
    "armchair-round": 0.163,
    "beanbag": 0.121,
    "beanbag-sage": 0.118,
    "beanbag-terracotta": 0.125,
    "box": 0.020,
    "catbed": 0.035,
    "donutbed": 0.055,
    "tunnel": 0.211,
    "windowseat": 0.142,
  ]

  /// Where on an unturned sofa or window seat her standing origin goes and which way she faces: metres from the
  /// middle of its floor space, and her heading as the walker turns her (0 faces -z). The cushion is seldom in the
  /// middle (a back or arms take the rest), and facing the open side keeps her out of them. Read off each model by
  /// `tools/cat-motion/run.sh seats`, with her standing body round the point and her seated body a little ahead of
  /// it both on the cushion.
  static let points: [String: (x: Double, z: Double, heading: Double)] = [
    "armchair": (-0.002, 0.032, .pi),
    "armchair-round": (0.043, -0.001, -.pi / 2),
    "beanbag": (0.050, -0.001, -.pi / 2),
    "beanbag-sage": (0.051, -0.001, -.pi / 2),
    "beanbag-terracotta": (0.050, 0.003, -.pi / 2),
    "windowseat": (-0.064, 0.030, .pi),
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
