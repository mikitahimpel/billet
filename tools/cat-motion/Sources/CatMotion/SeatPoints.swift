import DecorInterface
import Foundation
import simd

// Part of `cat-motion seats`: on each sofa and window seat, unturned, where her seated body fits lowest and which
// way is open, against `CatSeats.points`.
enum SeatPoints {
  /// How close to its edge a seat point may come: she sits with her body on the piece, not over its rim.
  static let rim: Float = 0.04
  static let searchStep: Float = 0.01
  /// Points whose mean top is within this of the lowest count as equally low.
  static let even: Float = 0.003
  /// The share of her body's circle that must be over the piece for a point to count.
  static let onPiece: Float = 0.9
  /// How far out from the seat point a side is looked at, to tell the open side from a back or an arm.
  static let lookFrom: Float = 0.06
  static let lookTo: Float = 0.14
  /// How far a measured point may be from the table's before `seats` fails: about a grid step of the search.
  static let reach: Float = 0.015

  /// The headings she can face, as the walker turns her (0 faces -z), with the way each faces.
  static let headings: [(heading: Double, ahead: SIMD2<Float>)] = [
    (.pi, [0, 1]), (-.pi / 2, [1, 0]), (0, [0, -1]), (.pi / 2, [-1, 0]),
  ]

  /// Prints one line per piece; false when one is off the table or missing from it.
  static func check() throws -> Bool {
    var good = true
    print("piece                    seat point (mm)     heading   the app's")
    for item in DecorItem.all where CatSeats.turns(item) && !item.isBase {
      let placement = Placement(item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: 0)
      let triangles = try itemTriangles(item: item.id, placement: placement)
      let (width, depth) = DecorLayout.footprint(of: item, eighthTurns: 0)
      guard let point = lowest(in: triangles, halfX: Float(width / 2), halfZ: Float(depth / 2)) else {
        print("\(item.id): nowhere her body fits")
        good = false
        continue
      }
      let heading = open(from: point, in: triangles)
      let used = CatSeats.point(of: item.id)
      let near = used.map { simd_distance(SIMD2(Float($0.x), Float($0.z)), point) <= reach } ?? false
      let same = used.map { abs($0.heading - heading) < 1e-6 } ?? false
      let usedText = used.map { String(format: "%.0f %.0f, %.2f", $0.x * 1000, $0.z * 1000, $0.heading) } ?? "missing"
      print(String(
        format: "%@ %6.0f %6.0f      %6.2f    %@%@", item.id.padding(toLength: 24, withPad: " ", startingAt: 0),
        point.x * 1000, point.y * 1000, heading, usedText, near && same ? "" : "  <- off"))
      good = good && near && same
    }
    return good
  }

  /// Where in the footprint the tops under her body are lowest at their 90th percentile, so no back or arm stands
  /// into her (a lower front lip does not pull her over the edge, as an average would), with nearly all of her
  /// body over the piece. A flat cushion scores the same over a stretch: the middle of every
  /// point within `even` of the best, not the first one the search meets.
  static func lowest(in triangles: [Triangle], halfX: Float, halfZ: Float) -> SIMD2<Float>? {
    let whole = Seats.tops(at: .zero, within: Seats.bodyReach, in: [Triangle.flat]).count
    var scored: [(point: SIMD2<Float>, mean: Float)] = []
    var x = -halfX + rim
    while x <= halfX - rim {
      var z = -halfZ + rim
      while z <= halfZ - rim {
        let point = SIMD2(x, z)
        let found = Seats.tops(at: point, within: Seats.bodyReach, in: triangles)
        if Float(found.count) >= onPiece * Float(whole) {
          scored.append((point, found[found.count * 9 / 10]))
        }
        z += searchStep
      }
      x += searchStep
    }
    guard let best = scored.map(\.mean).min() else { return nil }
    let near = scored.filter { $0.mean <= best + even }.map(\.point)
    return near.reduce(.zero, +) / Float(near.count)
  }

  /// The heading whose side, from `lookFrom` to `lookTo` out of `point`, stands lowest: where she looks out
  /// from, away from a back or an arm. Off the piece counts as the floor.
  static func open(from point: SIMD2<Float>, in triangles: [Triangle]) -> Double {
    var best: (heading: Double, height: Float)?
    for side in headings {
      var total: Float = 0
      var count: Float = 0
      var out = lookFrom
      while out <= lookTo {
        let top = Tops.highest(at: point + side.ahead * out, in: triangles).map { $0 - ItemMeshes.floorY } ?? 0
        total += top
        count += 1
        out += searchStep
      }
      let height = total / count
      if height < (best?.height ?? .infinity) { best = (side.heading, height) }
    }
    return best?.heading ?? .pi
  }
}

extension Triangle {
  /// A floor-wide face, to count how many samples a body's circle has where nothing is missing.
  fileprivate static let flat = Triangle(a: [-10, 0, -10], b: [10, 0, -10], c: [0, 0, 10])
}
