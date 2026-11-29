import DecorInterface
import Foundation

// seat-sweep <out.json>
// The points round the cat's standing body (CatHop.sweep) through each jump the Living room as it comes plans:
// up onto the games cabinet's lid and down, standing on it, and up onto the window seat and down for comparison.

let floor = 0.023
let floorTop = 0.014
let scale = 0.68
let layout = DecorLayout()
var out: [String: [[[Double]]]] = [:]

func points(_ sweep: [[CatHop.Point]]) -> [[[Double]]] { sweep.map { $0.map { [$0.x, $0.y, $0.z] } } }

func standing(at top: CatHop.Point, yaw: Double) -> [[[Double]]] {
  let ahead = (top.x - 0.0001 * sin(yaw), top.y, top.z - 0.0001 * cos(yaw))
  return [points(CatHop.sweep(from: top, to: ahead, scale: scale))[0]]
}

guard let lid = layout.cabinetLid(floor: floor, floorTop: floorTop, scale: scale) else {
  print("NO LID"); exit(1)
}
let takeoff = (lid.takeoff.x, floor, lid.takeoff.z)
out["lid-up"] = points(CatHop.sweep(from: takeoff, to: lid.top, scale: scale))
out["lid-down"] = points(CatHop.sweep(from: lid.top, to: takeoff, scale: scale))
out["lid-standing"] = standing(at: lid.top, yaw: lid.yaw)
// DioramaScene.arrange: the sill's landing and the stop the room picks for it.
let sillTop = (-0.38, 0.295, 0.01)
if let near = layout.visitStop("sill"),
  let sill = layout.takeoff(
    onto: sillTop, near: near, walkFrom: layout.spawnSpot(), floor: floor, floorTop: floorTop, scale: scale)
{
  let from = (sill.point.x, floor, sill.point.z)
  out["sill-up"] = points(CatHop.sweep(from: from, to: sillTop, scale: scale))
  out["sill-down"] = points(CatHop.sweep(from: sillTop, to: from, scale: scale))
}
print("LID takeoff \(lid.takeoff) top \(lid.top) yaw \(lid.yaw)")
let data = try JSONSerialization.data(withJSONObject: out)
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
