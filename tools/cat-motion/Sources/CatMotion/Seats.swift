import DecorInterface
import Foundation
import simd

// cat-motion seats
// For every piece she sits or lies on, the top of its model under her seat point, against the surface the app seats
// her on: shop pieces stood in the middle of the room unturned, at the middle of their floor space, against
// `CatSeats`; the room's own bed, window seat and tree where they stand, against `HomeCatAnchors`. Exits 1 when one
// is more than `CatSeats.tolerance` off or missing, so a new or remodelled piece is measured before she floats.
enum Seats {
  /// Her seat covers about this far round the point: the median of the tops within it is the surface she sits on,
  /// so a seam or a sprinkle under the exact point does not move her.
  static let radius: Float = 0.025
  static let step: Float = 0.005
  /// The tree's top is a soft pad (make_room.py) that she presses 5 mm into: `treeTop` sits her 4 mm above it,
  /// not `CatSeats.gap`.
  static let treePadGive: Float = 0.005

  static func main() throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    var failed = false
    print("piece                    model top   the app's   off (mm)")
    for item in DecorItem.all where CatSeats.sitsOn(item) && !item.isBase {
      let placement = Placement(item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: 0)
      let triangles = try itemTriangles(item: item.id, placement: placement)
      let used = CatSeats.surface(of: item.id).map { Float($0) }
      failed = !check(item.id, measured: surface(at: .zero, in: triangles), used: used) || failed
    }
    let room = DecorLayout()
    let gap = Float(CatSeats.gap)
    let own: [(id: String, at: SIMD3<Float>, used: Float)] = [
      ("base-donutbed", HomeCatAnchors.bedSeat, HomeCatAnchors.bedDish),
      ("base-windowseat", HomeCatAnchors.windowSeatTop, HomeCatAnchors.windowSeatTop.y - ItemMeshes.floorY - gap),
      ("base-cattree", HomeCatAnchors.treeTop, HomeCatAnchors.treeTop.y - ItemMeshes.floorY - gap + treePadGive),
    ]
    for piece in own {
      guard let placement = room.allPlacements(in: .home).first(where: { $0.item == piece.id }) else {
        print("\(piece.id): not in the room")
        failed = true
        continue
      }
      let triangles = try itemTriangles(item: piece.id, placement: placement, in: room)
      let measured = surface(at: SIMD2(piece.at.x, piece.at.z), in: triangles)
      failed = !check(piece.id, measured: measured, used: piece.used) || failed
    }
    exit(failed ? 1 : 0)
  }

  /// Prints one line; false when the app's surface is missing or further off the model's than the tolerance.
  private static func check(_ id: String, measured: Float?, used: Float?) -> Bool {
    guard let measured else {
      print("\(id): nothing under her seat point")
      return false
    }
    let off = used.map { ($0 - measured) * 1000 }
    let good = off.map { abs($0) <= Float(CatSeats.tolerance) * 1000 } ?? false
    let usedText = used.map { String(format: "%.1f mm", $0 * 1000) } ?? "missing"
    let offText = off.map { String(format: "%+.1f", $0) } ?? "-"
    print(String(
      format: "%@ %8.1f mm %@ %@%@", id.padding(toLength: 24, withPad: " ", startingAt: 0), measured * 1000,
      usedText.leftPadded(to: 12), offText.leftPadded(to: 9), good ? "" : "  <- off"))
    return good
  }

  /// The median height above the floor's top of the highest faces within `radius` of `point`.
  static func surface(at point: SIMD2<Float>, in triangles: [Triangle]) -> Float? {
    var tops: [Float] = []
    var x = -radius
    while x <= radius {
      var z = -radius
      while z <= radius {
        if x * x + z * z <= radius * radius,
          let top = Tops.highest(at: point + SIMD2(x, z), in: triangles)
        {
          tops.append(top - ItemMeshes.floorY)
        }
        z += step
      }
      x += step
    }
    guard !tops.isEmpty else { return nil }
    return tops.sorted()[tops.count / 2]
  }
}

extension String {
  fileprivate func leftPadded(to width: Int) -> String {
    String(repeating: " ", count: max(0, width - count)) + self
  }
}
