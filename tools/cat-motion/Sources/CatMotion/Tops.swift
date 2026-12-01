import DecorInterface
import Foundation
import simd

// cat-motion tops <item> [<step mm>] [<u> <v> <eighth turns>]
// The top of a piece in the room as it comes, or stood at u, v and turned, seen from above: for each spot on a
// grid over it, how high its model's highest face there stands above the floor's top, in mm ("." where nothing
// is), and the footprint the room's rules give it. The numbers to read her seats and stops off the real model.
enum Tops {
  /// `tops stops <item> <u> <v> <eighth turns>`: her bed side, the ball's stop and each seat's approach in the
  /// room as it comes with `item` moved there, and how far each is from the nearest piece.
  static func stops(_ arguments: [String]) {
    let at = arguments.dropFirst().compactMap { Int($0) }
    var layout = DecorLayout()
    if let item = arguments.first, at.count == 3 {
      layout = layout.putting(Placement(item: item, surface: .floor, u: at[0], v: at[1], eighthTurns: at[2]))
    }
    let occupancy = layout.occupancy()
    func line(_ name: String, _ p: Occupancy.Point?) {
      guard let p else { return print("\(name): none") }
      print(String(format: "%@: %.3f %.3f, %.0f mm from the nearest piece", name, p.x, p.z,
        occupancy.distanceToPiece(from: p) * 1000))
    }
    line("bed side", layout.spawnSpot())
    line("ball", layout.visitStop("ball"))
    for plan in layout.catSpots() { line("\(plan.item) approach", plan.approach) }
  }

  static func main(_ arguments: [String]) throws {
    if arguments.first == "stops" {
      stops(Array(arguments.dropFirst()))
      return
    }
    guard let item = arguments.first else {
      print("usage: cat-motion tops <item> [<step mm>] [<u> <v> <eighth turns>]")
      exit(2)
    }
    let step = (arguments.dropFirst().first.flatMap(Float.init) ?? 10) / 1000
    var layout = DecorLayout()
    let at = arguments.dropFirst(2).compactMap { Int($0) }
    if at.count == 3 {
      let moved = Placement(item: item, surface: .floor, u: at[0], v: at[1], eighthTurns: at[2])
      layout = layout.putting(moved)
    }
    guard let placement = layout.allPlacements(in: .home).first(where: { $0.item == item }) else {
      print("tops: \(item) is not in the room")
      exit(2)
    }
    if let shop = DecorItem.item(shopID: item) {
      let (width, depth) = DecorLayout.footprint(of: shop, eighthTurns: placement.eighthTurns)
      print(String(
        format: "footprint: %.3f x %.3f round x %.3f z %.3f", width, depth, DecorGrid.metres(placement.u),
        DecorGrid.metres(placement.v)))
    }
    let triangles = try itemTriangles(item: item, placement: placement, in: layout)
    let points = triangles.flatMap { [$0.a, $0.b, $0.c] }
    let lo = points.reduce(SIMD3<Float>(repeating: .infinity)) { simd_min($0, $1) }
    let hi = points.reduce(SIMD3<Float>(repeating: -.infinity)) { simd_max($0, $1) }
    print(String(format: "%@: x %.3f…%.3f, y %.3f…%.3f, z %.3f…%.3f", item, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
    print("rows are z, columns x, from the low corner, every \(Int(step * 1000)) mm; mm above the floor's top")
    var x = lo.x
    var header = "      z\\x"
    while x <= hi.x {
      header += String(format: "%5.0f", x * 1000)
      x += step
    }
    print(header)
    var z = lo.z
    while z <= hi.z {
      var line = String(format: "%9.0f", z * 1000)
      x = lo.x
      while x <= hi.x {
        let top = highest(at: SIMD2(x, z), in: triangles)
        line += top.map { String(format: "%5.0f", ($0 - ItemMeshes.floorY) * 1000) } ?? "    ."
        x += step
      }
      print(line)
      z += step
    }
  }

  /// The highest face over a spot, by a vertical line through it.
  static func highest(at point: SIMD2<Float>, in triangles: [Triangle]) -> Float? {
    var best: Float?
    for t in triangles {
      guard let y = height(of: t, at: point) else { continue }
      best = max(best ?? y, y)
    }
    return best
  }

  private static func height(of t: Triangle, at p: SIMD2<Float>) -> Float? {
    let a = SIMD2(t.a.x, t.a.z)
    let b = SIMD2(t.b.x, t.b.z)
    let c = SIMD2(t.c.x, t.c.z)
    let area = cross(b - a, c - a)
    guard abs(area) > 1e-12 else { return nil }
    let u = cross(b - p, c - p) / area
    let v = cross(c - p, a - p) / area
    let w = 1 - u - v
    guard u >= 0, v >= 0, w >= 0 else { return nil }
    return u * t.a.y + v * t.b.y + w * t.c.y
  }

  private static func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { a.x * b.y - a.y * b.x }
}
