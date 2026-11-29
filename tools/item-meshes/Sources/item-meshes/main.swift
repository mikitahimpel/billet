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
var failures: [String] = []
var openShells: [(String, Int, Int)] = []
let wanted = Set(CommandLine.arguments.dropFirst())
let items = DecorItem.all.filter { wanted.isEmpty || wanted.contains($0.id) }

/// The footprint and height the rules give `item` turned `eighthTurns`, against its model's box.
func compareBox(_ item: DecorItem, eighthTurns: Int) throws {
  let placement = Placement(item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: eighthTurns, space: item.base?.space ?? .living)
  let box = Bounds(try itemTriangles(item: item.id, placement: placement))
  let footprint = DecorLayout.footprint(of: item, eighthTurns: eighthTurns)
  let turn = "turn \(eighthTurns)/8"
  let wide = box.size.x - Float(footprint.width)
  let deep = box.size.z - Float(footprint.depth)
  if abs(wide) > tolerance || abs(deep) > tolerance {
    findings.append(Finding(item: item.id, text: "\(turn): model \(mm(wide)) mm across, \(mm(deep)) mm deep against its footprint "
      + String(format: "%.3f x %.3f", footprint.width, footprint.depth)))
  }
  let off = SIMD2(box.centre.x, box.centre.z)
  if simd_length(off) > tolerance {
    findings.append(Finding(item: item.id, text: "\(turn): model's middle \(mm(off.x)), \(mm(off.y)) mm off its cell's middle"))
  }
  guard eighthTurns == 0 else { return }
  let top = box.high.y - ItemMeshes.floorY - Float(item.height)
  if abs(top) > tolerance {
    findings.append(Finding(item: item.id, text: "top \(mm(top)) mm against its height \(item.height)"))
  }
  let bottom = box.low.y - ItemMeshes.floorY
  if abs(bottom) > tolerance {
    findings.append(Finding(item: item.id, text: "bottom \(mm(bottom)) mm off the floor's top"))
  }
}

/// Where catSpots seats her on `item` standing alone in the middle of the room: how far the model is above her paws
/// under each point of her outline, and how far she stands above it.
func compareSeat(_ item: DecorItem, use: CatUse) throws {
  let share = use == .crate ? 0.6 : 0.9
  let placement = Placement(item: item.id, surface: .floor, u: 0, v: 0, eighthTurns: 0)
  let triangles = try itemTriangles(item: item.id, placement: placement)
  let paws = ItemMeshes.floorY + Float(item.height * share) - pawsBelowOrigin
  let turn = simd_quatf(angle: seatYaw, axis: [0, 1, 0])
  var inside: [(String, Float)] = []
  var gaps: [Float] = []
  for (point, name) in zip(outline, outlineNames) {
    let turned = turn.act(SIMD3(point.x, 0, point.y) * catScale)
    let heights = hits(at: [turned.x, turned.z], in: triangles)
    if let deepest = heights.filter({ $0 > paws + contact && $0 < paws + bodyHeight }).max() {
      inside.append((name, deepest - paws))
    }
    if let under = heights.filter({ $0 <= paws + contact }).max() { gaps.append(paws - under) }
  }
  let seat = "seat (\(use.rawValue), \(share) of height)"
  if !inside.isEmpty {
    let parts = inside.sorted { $0.1 > $1.1 }.map { "\($0.0) \(mm($0.1))" }.joined(separator: ", ")
    findings.append(Finding(item: item.id, text: "\(seat): the model rises into her, mm above her paws: \(parts)"))
  }
  if let floating = gaps.min(), floating > tolerance {
    findings.append(Finding(item: item.id, text: "\(seat): her paws \(mm(floating)) mm above the nearest top under her"))
  }
  if gaps.count < outline.count - inside.count {
    findings.append(Finding(item: item.id, text: "\(seat): \(outline.count - gaps.count) points of her outline over nothing"))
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
        failures.append("\(item.id): fit measure \(measure) against size \(item.size): not sized as DecorStage sizes it")
      }
    }
    print(String(format: "%@  %d triangles  %.0f ms, cached %.1f ms", item.id, triangles.count, first * 1000, cached * 1000))
    guard item.mount == .floor else { continue }
    for eighthTurns in [0, 1, 2] { try compareBox(item, eighthTurns: eighthTurns) }
    if let use = item.cat, use != .post { try compareSeat(item, use: use) }
  } catch {
    failures.append("\(item.id): \(error)")
  }
}

do {
  let fixtures = try roomFixtureTriangles()
  let box = Bounds(fixtures)
  print("Room_furniture  \(fixtures.count) triangles, from \(box.low) to \(box.high)")
} catch {
  failures.append("Room_furniture: \(error)")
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
