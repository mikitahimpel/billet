import DecorInterface
import Foundation
import simd

/// Something she must keep out of: a piece standing in the room, a wall, a baseboard or the floor.
struct Obstacle {
  enum Shape {
    /// A piece's field, built where `canonical` stood it; `yaw` and the two centres carry a room point there.
    case field(SolidField, yaw: Float, from: SIMD3<Float>, to: SIMD3<Float>)
    /// Everything with the coordinate `axis` below `limit`; `top` when she can stand on it (the floor).
    case below(axis: Int, limit: Float, top: Bool)
    case box(center: SIMD3<Float>, half: SIMD3<Float>)
  }

  let name: String
  /// A rug, cushion or blanket: it lies on the floor and pieces stand on it.
  let flat: Bool
  let shape: Shape
  /// The room's box round it, to pass by most of her points at once.
  let lo: SIMD3<Float>
  let hi: SIMD3<Float>
  /// The faces, room metres, for the pictures; empty for walls and the floor.
  let facets: [Facet]

  /// How deep `point` is inside, and how far it is up to the top of what it is in; nil outside.
  func probe(_ point: SIMD3<Float>) -> (depth: Float, toTop: Float)? {
    guard all(point .>= lo), all(point .<= hi) else { return nil }
    switch shape {
    case .field(let field, let yaw, let from, let to):
      let local = simd_quatf(angle: -yaw, axis: [0, 1, 0]).act(point - from) + to
      return field.probe(local)
    case .below(let axis, let limit, let top):
      let depth = limit - point[axis]
      guard depth > 0 else { return nil }
      return (depth, top ? depth : .infinity)
    case .box(let center, let half):
      let inside = half - simd_abs(point - center)
      let depth = min(inside.x, inside.y, inside.z)
      guard depth > 0 else { return nil }
      return (depth, center.y + half.y - point.y)
    }
  }
}

/// Where each piece's faces come from: the model the room draws (`itemTriangles`), drawn shifted flush as `layout`
/// has it. `CAT_BOXES=1` stands boxes from the catalogue's sizes in for them (the window seat's and the tree's
/// parts from Tools/make_room.py), to compare with the footprint-and-height view the room's plan has.
enum PieceShapes {
  static let boxed = ProcessInfo.processInfo.environment["CAT_BOXES"] != nil

  static func facets(item: String, placement: Placement, in layout: DecorLayout?) throws -> [Facet] {
    if boxed { return try boxes(item: item, placement: placement).flatMap(\.facets) }
    let triangles =
      if let layout { try itemTriangles(item: item, placement: placement, in: layout) } else {
        try itemTriangles(item: item, placement: placement)
      }
    return triangles.map { ($0.a, $0.b, $0.c) }
  }

  /// The round window, the shelf, the picture and the fairy lights' wire, which never move.
  static func fixtures() -> [Facet] {
    guard !boxed, let triangles = try? roomFixtureTriangles() else { return [] }
    return triangles.map { ($0.a, $0.b, $0.c) }
  }

  /// Whether the faces are the pieces' meshes or stand-in boxes, for the report.
  static var source: String { boxed ? "boxes (CAT_BOXES)" : "the room's own models (itemTriangles)" }

  struct Part {
    let center: SIMD3<Float>
    let half: SIMD3<Float>
    let yaw: Float

    var facets: [Facet] {
      let turn = simd_quatf(angle: yaw, axis: [0, 1, 0])
      func corner(_ sx: Float, _ sy: Float, _ sz: Float) -> SIMD3<Float> {
        center + turn.act(half * SIMD3(sx, sy, sz))
      }
      let c = [
        corner(-1, -1, -1), corner(1, -1, -1), corner(1, 1, -1), corner(-1, 1, -1),
        corner(-1, -1, 1), corner(1, -1, 1), corner(1, 1, 1), corner(-1, 1, 1),
      ]
      let quads = [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
      return quads.flatMap { q in [(c[q[0]], c[q[1]], c[q[2]]), (c[q[0]], c[q[2]], c[q[3]])] }
    }
  }

  private static let floorTop: Float = 0.014

  private static func boxes(item id: String, placement: Placement) throws -> [Part] {
    guard let item = DecorItem.item(shopID: id), placement.surface == .floor else { return [] }
    let yaw = Float(placement.angle)
    let layout = DecorLayout().putting(placement)
    if let frame = PieceFrame(id, in: layout), let parts = ownParts[id] {
      return parts.map { Part(center: frame.map($0.center), half: $0.half, yaw: yaw) }
    }
    let height = max(Float(item.height), 0.004)
    let center: SIMD3<Float> = [
      Float(DecorGrid.metres(placement.u)), floorTop + height / 2, Float(DecorGrid.metres(placement.v)),
    ]
    return [Part(center: center, half: [Float(item.width) / 2, height / 2, Float(item.depth) / 2], yaw: yaw)]
  }

  /// The window seat (window_seat()) and the cat tree (cat_tree()) where they come, part by part: both are open
  /// under a top she jumps onto, which a box from the floor would fill.
  private static let ownParts: [String: [Part]] = [
    "base-windowseat": [
      Part(center: [-0.41, 0.262, 0], half: [0.095, 0.011, 0.21], yaw: 0),
      Part(center: [-0.322, 0.238, 0], half: [0.012, 0.017, 0.2], yaw: 0),
      Part(center: [-0.465, 0.226, -0.15], half: [0.035, 0.025, 0.011], yaw: 0),
      Part(center: [-0.465, 0.226, 0.15], half: [0.035, 0.025, 0.011], yaw: 0),
    ],
    "base-cattree": [
      Part(center: [0.36, floorTop + 0.015, -0.36], half: [0.1, 0.015, 0.1], yaw: 0),
      Part(center: [0.36, floorTop + 0.18, -0.36], half: [0.03, 0.16, 0.03], yaw: 0),
      Part(center: [0.36, floorTop + 0.35, -0.36], half: [0.0707, 0.015, 0.0707], yaw: 0),
    ],
  ]
}

/// Each piece's field, built once at a placement of its own and carried to wherever a layout stands it, when
/// its faces there are the same faces turned and moved; built again where they are not (a piece drawn shifted
/// toward a wall or a neighbour).
final class SolidCache {
  private struct Built {
    let field: SolidField
    let center: SIMD3<Float>
    let facets: [Facet]
  }

  private var canonical: [String: Built] = [:]
  /// The room's fixed furniture, built once.
  lazy var fixtures: Obstacle? = {
    let facets = PieceShapes.fixtures()
    guard !facets.isEmpty else { return nil }
    let (lo, hi) = Self.bounds(facets)
    let field = SolidField(facets)
    openParts["room fixtures"] = field.openParts
    let center = Self.center(facets)
    return Obstacle(
      name: "room fixtures", flat: false, shape: .field(field, yaw: 0, from: center, to: center),
      lo: lo - SolidField.step, hi: hi + SolidField.step, facets: facets)
  }()
  private var exact: [String: Built] = [:]
  /// Pieces whose faces could not be had, with why, for the report.
  private(set) var failures: [String: String] = [:]
  /// Parts that are no closed shell, by piece.
  private(set) var openParts: [String: Int] = [:]

  /// Faces of a layout carried onto its canonical ones may be off by this much before the field is built anew.
  private static let carryTolerance: Float = 0.001

  func obstacle(_ placement: Placement, in layout: DecorLayout) -> Obstacle? {
    guard let item = DecorItem.item(shopID: placement.item) else { return nil }
    let facets: [Facet]
    do {
      facets = try PieceShapes.facets(item: placement.item, placement: placement, in: layout)
    } catch {
      failures[placement.item] = "\(error)"
      return nil
    }
    guard !facets.isEmpty else { return nil }
    let center = Self.center(facets)
    let (lo, hi) = Self.bounds(facets)
    let pad = SolidField.step
    if let base = built(placement.item), let yaw = Self.carry(base.facets, base.center, onto: facets, center) {
      return Obstacle(
        name: placement.item, flat: item.isFlat, shape: .field(base.field, yaw: yaw, from: center, to: base.center),
        lo: lo - pad, hi: hi + pad, facets: facets)
    }
    let key = "\(placement.item) \(placement.surface) \(placement.u) \(placement.v) \(placement.eighthTurns)"
    let own = exact[key] ?? Built(field: SolidField(facets), center: center, facets: facets)
    exact[key] = own
    openParts[placement.item] = own.field.openParts
    return Obstacle(
      name: placement.item, flat: item.isFlat, shape: .field(own.field, yaw: 0, from: center, to: center),
      lo: lo - pad, hi: hi + pad, facets: facets)
  }

  /// The piece standing at the middle of the room unturned, built once.
  private func built(_ item: String) -> Built? {
    if let found = canonical[item] { return found }
    let placement = Placement(item: item, surface: .floor, u: 0, v: 0, eighthTurns: 0)
    guard let facets = try? PieceShapes.facets(item: item, placement: placement, in: nil), !facets.isEmpty
    else { return nil }
    let made = Built(field: SolidField(facets), center: Self.center(facets), facets: facets)
    canonical[item] = made
    openParts[item] = made.field.openParts
    return made
  }

  private static func center(_ facets: [Facet]) -> SIMD3<Float> {
    var sum = SIMD3<Float>.zero
    for f in facets { sum += f.0 + f.1 + f.2 }
    return sum / Float(3 * facets.count)
  }

  private static func bounds(_ facets: [Facet]) -> (SIMD3<Float>, SIMD3<Float>) {
    var lo = SIMD3<Float>(repeating: .infinity)
    var hi = SIMD3<Float>(repeating: -.infinity)
    for f in facets {
      for c in [f.0, f.1, f.2] {
        lo = simd_min(lo, c)
        hi = simd_max(hi, c)
      }
    }
    return (lo, hi)
  }

  /// The turn about the vertical that takes `base` (about `from`) onto `faces` (about `to`), face by face, if
  /// every corner lands within `carryTolerance`.
  private static func carry(_ base: [Facet], _ from: SIMD3<Float>, onto faces: [Facet], _ to: SIMD3<Float>)
    -> Float?
  {
    guard base.count == faces.count else { return nil }
    var dot: Float = 0
    var cross: Float = 0
    for (a, b) in zip(base, faces) {
      for (p, q) in [(a.0, b.0), (a.1, b.1), (a.2, b.2)] {
        let u = p - from, v = q - to
        dot += u.x * v.x + u.z * v.z
        cross += u.z * v.x - u.x * v.z
      }
    }
    let yaw = atan2(cross, dot)
    let turn = simd_quatf(angle: yaw, axis: [0, 1, 0])
    for (a, b) in zip(base, faces) {
      for (p, q) in [(a.0, b.0), (a.1, b.1), (a.2, b.2)]
      where simd_distance(turn.act(p - from) + to, q) > carryTolerance {
        return nil
      }
    }
    return yaw
  }
}

extension DecorLayout {
  /// What she must keep out of in the Home room: every piece standing in it, the two walls, their baseboards and
  /// the floor (DioramaScene.buildWalls and buildFloor).
  func obstacles(_ cache: SolidCache) -> [Obstacle] {
    let room: [Obstacle] = [
      Obstacle(
        name: "floor", flat: false, shape: .below(axis: 1, limit: 0.014, top: true), lo: [-1, -1, -1],
        hi: [1, 0.014, 1], facets: []),
      Obstacle(
        name: "back wall", flat: false, shape: .below(axis: 2, limit: -0.5, top: false), lo: [-1, -1, -1],
        hi: [1, 1, -0.5], facets: []),
      Obstacle(
        name: "left wall", flat: false, shape: .below(axis: 0, limit: -0.5, top: false), lo: [-1, -1, -1],
        hi: [-0.5, 1, 1], facets: []),
      Obstacle(
        name: "baseboard", flat: false, shape: .box(center: [-0.493, 0.025, 0], half: [0.007, 0.025, 0.5]),
        lo: [-0.5, 0, -0.5], hi: [-0.486, 0.05, 0.5], facets: []),
      Obstacle(
        name: "baseboard", flat: false, shape: .box(center: [0, 0.025, -0.493], half: [0.5, 0.025, 0.007]),
        lo: [-0.5, 0, -0.5], hi: [0.5, 0.05, -0.486], facets: []),
    ]
    return room + [cache.fixtures].compactMap { $0 } + allPlacements(in: .home).compactMap { cache.obstacle($0, in: self) }
  }
}
