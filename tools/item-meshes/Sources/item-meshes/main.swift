import BedroomPieces
import DecorInterface
import Foundation
import simd

// item-meshes [item ...]
// Reads every piece's model through itemTriangles, as the cat-motion harness does, and sets it against what the
// room's rules think it takes: its footprint and height, and where catSpots seats the cat on it. Exits non-zero
// only when the reading itself is wrong (a model missing, or a shop model not sized as DecorStage sizes it).

/// Off by more than this from the catalog counts as a disagreement: under half the 2.6 cm the cat's ways keep off
/// a piece, so anything reported can matter to whether she touches it.
let tolerance: Float = 0.01
/// A sized model's fit measure must come out at the catalog's size this closely, or the reading is not the app's.
let sizingSlack: Float = 0.001
/// The cat's standing origin is this far above what she stands on (the floor's top is 0.014, her floor 0.023).
let pawsBelowOrigin: Float = 0.009
/// How much of her stands above her paws, for what passes through her: her back is about this high standing.
let bodyHeight: Float = 0.12
/// What of a piece she can walk into: up to her head standing, about this far above the floor.
let catReach: Float = 0.2
/// A surface counts as inside her from this far above her paws, so the top she stands on never does.
let contact: Float = 0.005
/// `Stage.scale`, and the outline round her standing body in model units (`Stage.outline`), nose at -z.
let catScale: Float = 0.68
let outline: [SIMD2<Float>] = [
  [0, -0.17], [-0.04, -0.13], [0.04, -0.13], [-0.05, -0.06], [0.05, -0.06], [-0.05, 0.02], [0.05, 0.02],
  [-0.045, 0.08], [0.045, 0.08], [0, 0.1],
]
let outlineNames = [
  "nose", "left cheek", "right cheek", "left shoulder", "right shoulder", "left flank", "right flank",
  "left haunch", "right haunch", "rump",
]
/// The way she faces on a seat: `RoomController.cat(places:)`.
let seatYaw = Float.pi * 0.75

ItemMeshes.build = bedroomPiece

struct Bounds {
  var low = SIMD3<Float>(repeating: .infinity)
  var high = SIMD3<Float>(repeating: -.infinity)

  init(_ triangles: [Triangle]) {
    for triangle in triangles {
      for point in [triangle.a, triangle.b, triangle.c] {
        low = simd_min(low, point)
        high = simd_max(high, point)
      }
    }
  }

  var size: SIMD3<Float> { high - low }
  var centre: SIMD3<Float> { (high + low) / 2 }
}

/// Heights where a vertical line through (x, z) meets the triangles.
func hits(at point: SIMD2<Float>, in triangles: [Triangle]) -> [Float] {
  triangles.compactMap { triangle in
    let a = SIMD2(triangle.a.x, triangle.a.z)
    let b = SIMD2(triangle.b.x, triangle.b.z)
    let c = SIMD2(triangle.c.x, triangle.c.z)
    let area = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
    guard abs(area) > 1e-12 else { return nil }
    let u = ((b.x - point.x) * (c.y - point.y) - (c.x - point.x) * (b.y - point.y)) / area
    let v = ((c.x - point.x) * (a.y - point.y) - (a.x - point.x) * (c.y - point.y)) / area
    let w = 1 - u - v
    guard u >= 0, v >= 0, w >= 0 else { return nil }
    return u * triangle.a.y + v * triangle.b.y + w * triangle.c.y
  }
}

func mm(_ metres: Float) -> String { String(format: "%+.0f", metres * 1000) }

struct Finding {
  let item: String
  let text: String
}

var findings: [Finding] = []
/// Per piece and turn, how far its model reaches out of its footprint below `catReach`.
var outsides: [(item: String, eighthTurns: Int, reach: Float)] = []
var failures: [String] = []
var openShells: [(String, Int, Int)] = []
let wanted = Set(CommandLine.arguments.dropFirst())
let items = DecorItem.all.filter { wanted.isEmpty || wanted.contains($0.id) }

/// How far `point` lies outside the box `half` round the origin, on the floor plane; 0 inside.
func outside(_ point: SIMD3<Float>, half: SIMD2<Float>) -> Float {
  simd_length(simd_max(simd_abs(SIMD2(point.x, point.z)) - half, .zero))
}

/// The footprint and height the rules give `item` turned `eighthTurns`, against its model: how far the model reaches
/// out of the footprint where she is (below `catReach`), and how much footprint it leaves empty.
func compareBox(_ item: DecorItem, eighthTurns: Int) throws {
  let placement = Placement(
    item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: eighthTurns, space: item.base?.space ?? .living)
  let triangles = try itemTriangles(item: item.id, placement: placement)
  let box = Bounds(triangles)
  let footprint = DecorLayout.footprint(of: item, eighthTurns: eighthTurns)
  let half = SIMD2(Float(footprint.width), Float(footprint.depth)) / 2
  let turn = "turn \(eighthTurns)/8"
  let low = triangles.flatMap { [$0.a, $0.b, $0.c] }.filter { $0.y < ItemMeshes.floorY + catReach }
  if let reach = low.map({ outside($0, half: half) }).max(), reach > tolerance {
    outsides.append((item.id, eighthTurns, reach))
  }
  let empty = half * 2 - SIMD2(box.size.x, box.size.z)
  if eighthTurns == 0, max(empty.x, empty.y) > tolerance {
    let size = String(format: "%.3f x %.3f", footprint.width, footprint.depth)
    findings.append(Finding(item: item.id, text: "\(turn): footprint \(size)"
      + " is \(mm(empty.x)) mm wider and \(mm(empty.y)) mm deeper than the model"))
  }
  guard eighthTurns == 0 else { return }
  let top = box.high.y - ItemMeshes.floorY - Float(item.height)
  if abs(top) > tolerance {
    let peak = triangles.flatMap { [$0.a, $0.b, $0.c] }.max { $0.y < $1.y } ?? .zero
    let above = triangles.flatMap { [$0.a, $0.b, $0.c] }.filter { $0.y > ItemMeshes.floorY + Float(item.height) }
    let spread = Bounds(above.map { Triangle(a: $0, b: $0, c: $0) })
    let highest = above.isEmpty ? "" : ", highest at \(mm(peak.x)), \(mm(peak.z)) mm from its cell's middle;"
      + " above its height "
      + "from x \(mm(spread.low.x)) to \(mm(spread.high.x)), z \(mm(spread.low.z)) to \(mm(spread.high.z))"
    findings.append(Finding(item: item.id, text: "top \(mm(top)) mm against its height \(item.height)\(highest)"))
  }
  let bottom = box.low.y - ItemMeshes.floorY
  if abs(bottom) > tolerance {
    findings.append(Finding(item: item.id, text: "bottom \(mm(bottom)) mm off the floor's top"))
  }
}

/// Where catSpots seats her on a shop piece standing alone in the middle of the room
/// (`RoomController.cat(places:)`): its middle, `share` of its height up, facing 0.75 pi.
func compareShopSeat(_ item: DecorItem, use: CatUse) throws {
  let share = use == .crate ? 0.6 : 0.9
  let placement = Placement(item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: 0)
  let origin = SIMD3<Float>(0, ItemMeshes.floorY + Float(item.height * share), 0)
  try compareSeat(
    item.id, placement: placement, origin: origin, yaw: .pi * 0.75,
    label: "\(use.rawValue) seat, \(share) of height")
}

/// Where `DioramaScene.arrange` lands her on the room's own window seat and cat tree, as they come.
func compareBaseSeats() throws {
  let restYaw: Float = 0.75 + .pi
  // The round window's frame and the shelf stand over the sill: what never moves counts there.
  let fixtures = try roomFixtureTriangles()
  let seats: [(id: String, origin: SIMD3<Float>, label: String, extra: [Triangle])] = [
    ("base-windowseat", HomeCatAnchors.windowSeatTop, "sill landing, with the window and shelf", fixtures),
    ("base-cattree", HomeCatAnchors.treeTop, "tree top", []),
  ]
  for seat in seats {
    guard let base = DecorItem.item(shopID: seat.id)?.base else { continue }
    let placement = Placement(item: seat.id, surface: .floor, u: base.u, v: base.v, eighthTurns: 0)
    try compareSeat(
      seat.id, placement: placement, origin: seat.origin, yaw: restYaw, label: seat.label, with: seat.extra)
  }
}

/// How far the model is above her paws under each point of her standing outline, standing with her origin at
/// `origin` facing `yaw`, and how far she stands above it.
func compareSeat(
  _ id: String, placement: Placement, origin: SIMD3<Float>, yaw: Float, label seat: String, with extra: [Triangle] = []
) throws {
  let triangles = try itemTriangles(item: id, placement: placement) + extra
  let paws = origin.y - pawsBelowOrigin
  let turn = simd_quatf(angle: yaw, axis: [0, 1, 0])
  var inside: [(String, Float)] = []
  var gaps: [Float] = []
  var overNothing = 0
  for (point, name) in zip(outline, outlineNames) {
    let turned = turn.act(SIMD3(point.x, 0, point.y) * catScale) + origin
    let heights = hits(at: [turned.x, turned.z], in: triangles)
    if let deepest = heights.filter({ $0 > paws + contact && $0 < paws + bodyHeight }).max() {
      inside.append((name, deepest - paws))
    }
    if let under = heights.filter({ $0 <= paws + contact }).max() {
      gaps.append(paws - under)
    } else {
      overNothing += 1
    }
  }
  let centre = hits(at: [origin.x, origin.z], in: triangles).sorted().map { mm($0 - paws) }
  findings.append(Finding(
    item: id, text: "\(seat): surfaces under her origin, mm from her paws: \(centre.joined(separator: " "))"))
  if !inside.isEmpty {
    let parts = inside.sorted { $0.1 > $1.1 }.map { "\($0.0) \(mm($0.1))" }.joined(separator: ", ")
    findings.append(Finding(item: id, text: "\(seat): the model rises into her, mm above her paws: \(parts)"))
  }
  if let floating = gaps.min(), floating > tolerance {
    findings.append(Finding(item: id, text: "\(seat): her paws \(mm(floating)) mm above the nearest top under her"))
  }
  if overNothing > 0 {
    findings.append(Finding(item: id, text: "\(seat): \(overNothing) points of her outline over nothing"))
  }
}

for item in items {
  do {
    let start = Date()
    let placement = Placement(
      item: item.id, surface: item.mount == .wall ? .backWall : .floor, u: 0, v: 0, eighthTurns: 0,
      space: item.base?.space ?? .living)
    let triangles = try itemTriangles(item: item.id, placement: placement)
    let first = Date().timeIntervalSince(start)
    let again = Date()
    _ = try itemTriangles(item: item.id, placement: placement)
    let cached = Date().timeIntervalSince(again)
    let model = try ItemMeshes.model(for: item.id)
    if model.openEdges > 0 { openShells.append((item.id, model.openEdges, triangles.count)) }
    if !item.isBase, item.assetName != "" {
      let box = Bounds(triangles)
      let measure = item.fit == .width ? box.size.x : box.size.y
      if abs(measure - Float(item.size)) > sizingSlack {
        failures.append(
          "\(item.id): fit measure \(measure) against size \(item.size): not sized as DecorStage sizes it")
      }
    }
    let timing = String(format: "%.0f ms, cached %.1f ms", first * 1000, cached * 1000)
    print("\(item.id)  \(triangles.count) triangles  \(timing)")
    guard item.mount == .floor else { continue }
    for eighthTurns in 0..<8 { try compareBox(item, eighthTurns: eighthTurns) }
    if let use = item.cat, use != .post { try compareShopSeat(item, use: use) }
  } catch {
    failures.append("\(item.id): \(error)")
  }
}

do {
  if wanted.isEmpty || wanted.contains("base-windowseat") || wanted.contains("base-cattree") {
    try compareBaseSeats()
  }
} catch {
  failures.append("base seats: \(error)")
}

do {
  let fixtures = try roomFixtureTriangles()
  let box = Bounds(fixtures)
  print("Room_furniture  \(fixtures.count) triangles, from \(box.low) to \(box.high)")
} catch {
  failures.append("Room_furniture: \(error)")
}

print("\n## Models that reach out of their footprint below \(catReach) m (worst turn)")
let worst = Dictionary(grouping: outsides, by: \.item).compactMapValues { $0.max { $0.reach < $1.reach } }
for entry in worst.values.sorted(by: { $0.reach > $1.reach }) {
  let turns = outsides.filter { $0.item == entry.item && $0.reach > tolerance }.map { String($0.eighthTurns) }
  let at = "turn \(entry.eighthTurns)/8 (out at turns \(turns.joined(separator: ",")))"
  print("- \(entry.item): \(mm(entry.reach)) mm at \(at)")
}
print("\n## Models that disagree with the room's rules (\(Set(findings.map(\.item)).count) pieces)")
for finding in findings { print("- \(finding.item): \(finding.text)") }
print("\n## Open shells (edges with one face; ray parity is unreliable on these)")
for (id, edges, count) in openShells { print("- \(id): \(edges) open edges of \(count) triangles") }
if !failures.isEmpty {
  print("\n## Failures")
  for failure in failures { print("- \(failure)") }
  exit(1)
}
