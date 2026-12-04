import Foundation

/// Whether the cat's whole body keeps out of what stands in the room through a jump, from the
/// takeoff along the jump's arc to the landing, as `CatWalker.jump` flies it.
///
/// Points are in metres: x across the room, y up from the room's origin, z toward the front.
public enum CatHop {
  public typealias Point = (x: Double, y: Double, z: Double)

  /// Something solid as a box: its middle and half its size along each axis.
  public struct Solid: Equatable, Sendable {
    public let x, y, z: Double
    public let halfX, halfY, halfZ: Double

    /// Whether any of `poses` comes within `within` metres of the box along every axis.
    func isNear(_ poses: [(at: Point, yaw: Double, pitch: Double)], within: Double) -> Bool {
      poses.contains {
        abs($0.at.x - x) <= halfX + within && abs($0.at.y - y) <= halfY + within
          && abs($0.at.z - z) <= halfZ + within
      }
    }

    /// The same box grown by `margin` on every side.
    func grown(by margin: Double) -> Solid {
      Solid(
        x: x, y: y, z: z, halfX: halfX + margin, halfY: halfY + margin, halfZ: halfZ + margin)
    }

    /// Metres `point` lies inside, the least of its depths along the three axes; 0 outside.
    func depth(of point: Point) -> Double {
      let across = halfX - abs(point.x - x)
      let up = halfY - abs(point.y - y)
      let along = halfZ - abs(point.z - z)
      return max(0, min(across, up, along))
    }
  }

  /// Her standing body's side profile in the standing splat's model units, nose at -z: slices along
  /// her length, each with the lowest and the highest of the splats in it, the tail left out.
  static let profile: [(along: Double, low: Double, high: Double)] = [
    (-0.18, 0.159, 0.187), (-0.16, 0.111, 0.231), (-0.14, 0, 0.244), (-0.12, 0, 0.26),
    (-0.1, 0.001, 0.257), (-0.08, 0.024, 0.244), (-0.06, 0.05, 0.229), (-0.04, 0.053, 0.16),
    (-0.02, 0.052, 0.164), (0, 0.052, 0.168), (0.02, 0.049, 0.17), (0.04, 0, 0.17),
    (0.06, 0, 0.167), (0.08, 0.005, 0.162), (0.1, 0.12, 0.169),
  ]
  /// Model units from her middle to each flank.
  static let flank = 0.045
  /// Most model units between two points up a slice of the profile.
  static let rise = 0.03
  /// The height her body pitches about in flight, model units: her hips.
  static let hips = 0.11
  /// Metres a point may go deeper than it stands at the takeoff or the landing and still count as
  /// clear: the profile lies a little inside her fur.
  public static let brush = 0.005
  /// Metres from the room's middle to the inside of each wall.
  static let walls = 0.5
  /// Model units from her origin to the furthest point of `body`, pitched or not.
  static let reach = 0.3
  /// Steps the flight is checked at.
  static let samples = 40
  /// Metres a takeoff keeps her clear of every solid by: the profile is a sketch of her body, a few
  /// millimetres off where her paws and head swing out of it.
  static let clearance = 0.01
  /// The longest jump up onto a seat, metres along the floor.
  public static let longestUp = 0.4

  /// Points round her standing body, model units: x across, y up, z along with her nose at -z.
  static let body: [Point] = profile.flatMap { slice -> [Point] in
    let count = max(1, Int(((slice.high - slice.low) / rise).rounded(.up)))
    let heights = (0...count).map {
      slice.low + (slice.high - slice.low) * Double($0) / Double(count)
    }
    let middle = (slice.low + slice.high) / 2
    let flanks: [Point] = [(-flank, middle, slice.along), (flank, middle, slice.along)]
    return heights.map { (0, $0, slice.along) } + flanks
  }

  /// Her pitch at `u` of the flight, radians with her nose up: `CatWalker.jump`'s launch, flight,
  /// reach down and contact keys, eased between.
  static func pitch(at u: Double, up: Bool) -> Double {
    let keys: [(u: Double, pitch: Double)] =
      up
      ? [(0, 0.4), (0.3, 0.2), (0.75, -0.02), (1, -0.02)]
      : [(0, 0.05), (0.3, -0.25), (0.75, -0.3), (1, -0.3)]
    var index = 1
    while index < keys.count - 1 && u > keys[index].u { index += 1 }
    let a = keys[index - 1]
    let b = keys[index]
    let t = min(max((u - a.u) / (b.u - a.u), 0), 1)
    return a.pitch + (b.pitch - a.pitch) * t * t * (3 - 2 * t)
  }

  /// Her origin, heading and pitch through a jump from `from` to `to`: standing at the takeoff,
  /// then along the arc `CatWalker.jump` flies, facing the landing.
  static func poses(from: Point, to: Point) -> [(at: Point, yaw: Double, pitch: Double)] {
    let yaw = atan2(-(to.x - from.x), -(to.z - from.z))
    let up = to.y > from.y
    let arc = 0.03 + 0.4 * max(0, to.y - from.y)
    var poses: [(at: Point, yaw: Double, pitch: Double)] = [(from, yaw, 0)]
    for step in 0...samples {
      let u = Double(step) / Double(samples)
      let drop = up ? u : u * u
      let y = from.y + (to.y - from.y) * drop + 4 * arc * u * (1 - u)
      let at = (from.x + (to.x - from.x) * u, y, from.z + (to.z - from.z) * u)
      poses.append((at, yaw, pitch(at: u, up: up)))
    }
    return poses
  }

  /// `body` placed at `at` facing `yaw`, pitched by `pitch` about her hips, for a cat at `scale`.
  static func place(
    _ body: Point, at: Point, yaw: Double, pitch: Double, scale: Double
  ) -> Point {
    let y = body.y - hips
    let pitchedY = y * cos(pitch) - body.z * sin(pitch) + hips
    let pitchedZ = y * sin(pitch) + body.z * cos(pitch)
    let x = body.x * cos(yaw) + pitchedZ * sin(yaw)
    let z = -body.x * sin(yaw) + pitchedZ * cos(yaw)
    return (at.x + x * scale, at.y + pitchedY * scale, at.z + z * scale)
  }

  /// Points round her standing body through a jump from `from` to `to`, in metres: one list per step of the
  /// flight, the takeoff first and the landing last. For checks against what the room really draws.
  public static func sweep(from: Point, to: Point, scale: Double) -> [[Point]] {
    poses(from: from, to: to).map { pose in
      body.map { place($0, at: pose.at, yaw: pose.yaw, pitch: pose.pitch, scale: scale) }
    }
  }

  /// How deep any point of her standing body at `at`, facing `yaw`, is inside a solid or a wall, in metres;
  /// 0 when that is within a brush.
  public static func depth(
    standingAt at: Point, yaw: Double, among solids: [Solid], scale: Double
  ) -> Double {
    let deepest =
      body.map { point in
        let placed = place(point, at: at, yaw: yaw, pitch: 0, scale: scale)
        let wall = max(0, max(abs(placed.x), abs(placed.z)) - walls)
        return solids.reduce(wall) { max($0, $1.depth(of: placed)) }
      }.max() ?? 0
    return deepest > brush ? deepest : 0
  }

  /// How much deeper any point of her goes into a solid or a wall through the jump than it is at
  /// the takeoff or at the landing, in metres; 0 when that is within a brush.
  public static func depth(
    from: Point, to: Point, among solids: [Solid], scale: Double
  ) -> Double {
    let poses = poses(from: from, to: to)
    let near = solids.filter { $0.isNear(poses, within: reach * scale) }
    var beyond = 0.0
    for point in body {
      let depths = poses.map { pose in
        let at = place(point, at: pose.at, yaw: pose.yaw, pitch: pose.pitch, scale: scale)
        let wall = max(0, max(abs(at.x), abs(at.z)) - walls)
        return near.reduce(wall) { max($0, $1.depth(of: at)) }
      }
      let already = max(depths.first ?? 0, depths.last ?? 0)
      beyond = max(beyond, (depths.max() ?? 0) - already)
    }
    return beyond > brush ? beyond : 0
  }

  /// The parts of a piece that is no box from the floor to its top, in metres from its middle on
  /// the floor and up from the floor's top: the cat tree is a post under a round platform.
  static let parts: [String: [Solid]] = [
    "base-cattree": [
      Solid(x: 0, y: 0.015, z: 0, halfX: 0.1, halfY: 0.015, halfZ: 0.1),
      Solid(x: 0, y: 0.18, z: 0, halfX: 0.03, halfY: 0.16, halfZ: 0.03),
      // The round platform as the square inside it.
      Solid(x: 0, y: 0.35, z: 0, halfX: 0.071, halfY: 0.015, halfZ: 0.071),
    ]
  ]
}

extension DecorLayout {
  /// What she may not pass through in `room`: each piece on its floor, as a box up to its height
  /// above the floor's top at `floorTop`, or as its parts.
  public func solids(
    floorTop: Double, in room: DecorRoom = .home, leaving left: String? = nil
  ) -> [CatHop.Solid] {
    allPlacements(in: room).flatMap { placement -> [CatHop.Solid] in
      guard placement.surface == .floor, placement.item != left,
        let item = DecorItem.item(shopID: placement.item),
        !item.isFlat, let span = Self.span(of: placement, item: item)
      else { return [] }
      if let parts = CatHop.parts[item.id] {
        return parts.map {
          CatHop.Solid(
            x: span.x + $0.x, y: floorTop + $0.y, z: span.z + $0.z, halfX: $0.halfX,
            halfY: $0.halfY, halfZ: $0.halfZ)
        }
      }
      return [
        CatHop.Solid(
          x: span.x, y: floorTop + item.height / 2, z: span.z, halfX: span.halfX,
          halfY: item.height / 2, halfZ: span.halfZ)
      ]
    }
  }

  /// Where she takes off from the floor to jump up onto `top` and lands coming back down: the floor
  /// spot within `slack` metres of `near` she can stand on, walk to from `walkFrom`, and jump from
  /// with her whole body going least deep both ways through what stands there, grown by the
  /// clearance, the nearest to `near`
  /// among those as clear. `depth` is 0 when the jumps are clear. `floor` is her origin's height on
  /// the floor and `floorTop` the floor's own top.
  public func takeoff(
    onto top: CatHop.Point, near: Occupancy.Point, walkFrom: Occupancy.Point, floor: Double,
    floorTop: Double, scale: Double, slack: Double = 0.3, in room: DecorRoom = .home
  ) -> (point: Occupancy.Point, depth: Double)? {
    let occupancy = occupancy(in: room)
    let solids = solids(floorTop: floorTop, in: room).map { $0.grown(by: CatHop.clearance) }
    var best: (point: Occupancy.Point, depth: Double)?
    for point in floorSpots(near: near, within: slack) {
      guard !occupancy.isBlocked(at: point),
        hypot(point.x - top.x, point.z - top.z) <= CatHop.longestUp
      else { continue }
      let from = (point.x, floor, point.z)
      let up = CatHop.depth(from: from, to: top, among: solids, scale: scale)
      guard up < best?.depth ?? .infinity else { continue }
      let down = CatHop.depth(from: top, to: from, among: solids, scale: scale)
      let depth = max(up, down)
      guard depth < best?.depth ?? .infinity, occupancy.route(from: walkFrom, to: point) != nil
      else { continue }
      best = (point, depth)
      if depth == 0 { break }
    }
    return best
  }

  /// `near` and the grid points within `within` metres of it, nearest first.
  private func floorSpots(near: Occupancy.Point, within: Double) -> [Occupancy.Point] {
    let rings = Int((within / DecorGrid.step).rounded(.up))
    let u0 = DecorGrid.cell(near.x)
    let v0 = DecorGrid.cell(near.z)
    var spots: [(point: Occupancy.Point, distance: Double)] = [(near, 0)]
    for v in (v0 - rings)...(v0 + rings) {
      for u in (u0 - rings)...(u0 + rings) {
        let point = (DecorGrid.metres(u), DecorGrid.metres(v))
        let distance = hypot(point.0 - near.x, point.1 - near.z)
        if distance <= within { spots.append((point, distance)) }
      }
    }
    return spots.sorted { $0.distance < $1.distance }.map(\.point)
  }
}
