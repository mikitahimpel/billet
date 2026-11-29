import Foundation

/// How the cat comes round on the floor from the way she faces to set off for a point, chosen so
/// that no part of her passes through a piece on the way. Asked once, when she sets off from
/// standing.
///
/// Yaw is in radians about the vertical, as the room's scene has it: at yaw 0 she faces -z, and a
/// growing yaw turns her nose toward -x.
public struct CatTurn: Equatable, Sendable {
  public enum Way: Equatable, Sendable {
    /// She steers round as she walks off, the way the walk does from standing.
    case asSheWalks
    /// She steps `shift` metres away without turning, turns on the spot there, and walks off facing
    /// the point.
    case onTheSpot(shift: Offset)
  }

  public struct Offset: Equatable, Sendable {
    public let x: Double
    public let z: Double

    public static let zero = Offset(x: 0, z: 0)
  }

  /// How quickly she gets about, as the walk has it: metres a second, seconds to reach that speed
  /// from standing, radians a second.
  public struct Pace: Equatable, Sendable {
    public let walkSpeed: Double
    public let rampTime: Double
    public let turnRate: Double

    public init(walkSpeed: Double, rampTime: Double, turnRate: Double) {
      self.walkSpeed = walkSpeed
      self.rampTime = rampTime
      self.turnRate = turnRate
    }
  }

  /// Radians she comes round by: its sign is the side she turns to, positive to her left.
  public let sweep: Double
  public let way: Way
  /// Metres the deepest point of her outline gets into a piece on the way, beyond where it already
  /// is where she starts or arrives; 0 unless no way she can turn keeps clear.
  public let depth: Double

  /// Points round her standing body on the floor, in the standing splat's model units, x across and
  /// z along with her nose at -z: the nose, the cheeks, the shoulders, the flanks and the rump, a
  /// little inside her fur.
  public static let outline: [Occupancy.Point] = [
    (0, -0.17), (-0.04, -0.13), (0.04, -0.13), (-0.05, -0.06), (0.05, -0.06), (-0.05, 0.02),
    (0.05, 0.02), (-0.045, 0.08), (0.045, 0.08), (0, 0.1),
  ]

  /// `outline` in metres for a cat drawn at `scale`.
  public static func outline(scale: Double) -> [Occupancy.Point] {
    outline.map { ($0.x * scale, $0.z * scale) }
  }

  /// Within this many radians of straight behind, the shortest way round is a matter of a hair, so
  /// she takes whichever side keeps further from the pieces, and a hair either way gives the same
  /// side.
  static let nearlyBehind = 0.35
  /// Metres of room either way within which the two sides of a turn count as alike.
  static let sameRoom = 0.01
  /// Metres a point may go deeper into a piece than it was and still count as clear: the outline
  /// lies a little inside her fur, and the cat-motion harness counts a body deeper than this as in
  /// a piece.
  public static let brush = 0.005
  /// Radians between the poses a turn on the spot is checked at: her nose, the furthest point,
  /// moves 7 mm.
  static let sampleStep = 0.06
  /// Metres between the poses a step or a straight walk is checked at.
  static let slideStep = 0.005
  /// How far she may step away before she turns on the spot when neither side is clear where she
  /// stands, in metres, tried nearest first: a short shuffle, never a walk of its own.
  static let shifts = [0.01, 0.02, 0.03, 0.04, 0.05, 0.06]
  /// Directions she may step in, as eighths of a circle.
  static let shiftDirections = 8
  /// Seconds the walk's frames last, which the walking poses are traced at.
  static let frame = 1.0 / 60
}

extension CatTurn {
  typealias Pose = (at: Occupancy.Point, yaw: Double)

  /// The point `body` (relative to her, nose at -z) is at with her standing at `at` facing `yaw`.
  static func place(_ body: Occupancy.Point, at: Occupancy.Point, yaw: Double) -> Occupancy.Point {
    let c = cos(yaw)
    let s = sin(yaw)
    return (at.x + body.x * c + body.z * s, at.z - body.x * s + body.z * c)
  }

  /// The shortest way from `yaw` to `heading`, in (-pi, pi].
  static func shortest(from yaw: Double, to heading: Double) -> Double {
    let turn = remainder(heading - yaw, 2 * .pi)
    return turn == -.pi ? .pi : turn
  }

  static func facing(from a: Occupancy.Point, to b: Occupancy.Point) -> Double {
    atan2(-(b.x - a.x), -(b.z - a.z))
  }

  /// `error`, the turn left to the way ahead, taken round the side of `sweep` while more than a
  /// quarter turn of `sweep` is still to come: the side a walk keeps once it is chosen.
  public static func held(_ error: Double, sweep: Double, turned: Double) -> Double {
    guard abs(sweep - turned) > .pi / 2, (error > 0) != (sweep > 0) else { return error }
    return error + (sweep > 0 ? 2 * .pi : -2 * .pi)
  }

  /// Where she is, frame by frame, as the walk takes her from standing at `at` facing `yaw` to
  /// `target`, coming round to the side of `sweep`: the walk's own steering from standing
  /// (CatWalker.walk), without its small wander in pace, from the first step to the point.
  static func walkingPoses(
    at: Occupancy.Point, yaw: Double, sweep: Double, to target: Occupancy.Point, pace: Pace
  ) -> [Pose] {
    let gain = pace.walkSpeed / pace.rampTime
    var here = at
    var facing = yaw
    var speed = 0.0
    var turn = (value: 0.0, speed: 0.0)
    var turned = 0.0
    var poses: [Pose] = [(here, facing)]
    let longest = 6 + 4 * hypot(target.x - at.x, target.z - at.z) / pace.walkSpeed
    var time = 0.0
    while time < longest {
      time += frame
      let left = hypot(target.x - here.x, target.z - here.z)
      guard left > 0.012 else { break }
      let error = held(
        shortest(from: facing, to: Self.facing(from: here, to: target)), sweep: sweep,
        turned: turned)
      let facingIt = max(cos(error), 0)
      var goal = pace.walkSpeed * (0.2 + 0.8 * facingIt * facingIt)
      goal = min(goal, pace.turnRate * left / max(2 * abs(sin(error)), 0.2))
      goal = max(min(goal, (2 * gain * left).squareRoot()), 0.015)
      speed += min(max(goal - speed, -2 * gain * frame), gain * frame)
      let turnGoal = min(max(3.5 * error, -pace.turnRate), pace.turnRate)
      turn = follow(turn, to: turnGoal, rate: 11, frame)
      facing += turn.value * frame
      turned += turn.value * frame
      let stride = speed * frame
      guard stride < left else { break }
      here = (here.x - sin(facing) * stride, here.z - cos(facing) * stride)
      poses.append((here, facing))
    }
    poses.append((target, facing))
    return poses
  }

  /// A critically damped follow of `goal`, as the walk's glide has it.
  private static func follow(
    _ glide: (value: Double, speed: Double), to goal: Double, rate: Double, _ dt: Double
  ) -> (value: Double, speed: Double) {
    let off = glide.value - goal
    let pull = glide.speed + rate * off
    let decay = exp(-rate * dt)
    return (goal + (off + pull * dt) * decay, (glide.speed - rate * pull * dt) * decay)
  }

  /// Where she is as she steps `shift` from `at` facing `yaw`, turns by `sweep` there, and walks
  /// straight to `target`.
  static func spotPoses(
    at: Occupancy.Point, yaw: Double, sweep: Double, shift: Offset, to target: Occupancy.Point
  ) -> [Pose] {
    let end: Occupancy.Point = (at.x + shift.x, at.z + shift.z)
    var poses: [Pose] = []
    let stepSamples = Int((hypot(shift.x, shift.z) / slideStep).rounded(.up))
    for step in 0..<stepSamples {
      let u = Double(step) / Double(stepSamples)
      poses.append(((at.x + shift.x * u, at.z + shift.z * u), yaw))
    }
    let turnSamples = max(1, Int((abs(sweep) / sampleStep).rounded(.up)))
    for step in 0...turnSamples {
      poses.append((end, yaw + sweep * Double(step) / Double(turnSamples)))
    }
    let heading = facing(from: end, to: target)
    let walkSamples = Int((hypot(target.x - end.x, target.z - end.z) / slideStep).rounded(.up))
    for step in 0...walkSamples where walkSamples > 0 {
      let u = Double(step) / Double(walkSamples)
      poses.append(((end.x + (target.x - end.x) * u, end.z + (target.z - end.z) * u), heading))
    }
    return poses
  }
}

extension Occupancy {
  /// How she turns standing at `at`, facing `yaw`, to walk to `target`, with `outline` her body in
  /// metres.
  ///
  /// In order: the shortest way as she walks off, when that keeps her out of every piece; nearly
  /// straight behind, whichever way as she walks keeps further from the pieces; on the spot, the
  /// shortest way, then the long way; on the spot after a step of a few centimetres away, nearest
  /// first. When nothing is clear (a slot narrower than she is long), whichever of those goes least
  /// deep.
  public func turn(
    at: Point, from yaw: Double, toward target: Point, outline: [Point], pace: CatTurn.Pace
  ) -> CatTurn {
    let heading = CatTurn.facing(from: at, to: target)
    let short = CatTurn.shortest(from: yaw, to: heading)
    let long = short > 0 ? short - 2 * .pi : short + 2 * .pi
    let behind = abs(short) >= .pi - CatTurn.nearlyBehind

    let walks = (behind ? [short, long] : [short]).map { sweep in
      (
        sweep: sweep,
        poses: CatTurn.walkingPoses(at: at, yaw: yaw, sweep: sweep, to: target, pace: pace)
      )
    }
    let walkDepths = walks.map { (sweep: $0.sweep, depth: depth(along: $0.poses, outline)) }
    let clearWalks = zip(walks, walkDepths).filter { $1.depth == 0 }.map(\.0)
    if let chosen = roomiest(clearWalks, outline) {
      return CatTurn(sweep: chosen, way: .asSheWalks, depth: 0)
    }

    var best = walkDepths.min { $0.depth < $1.depth }.map {
      CatTurn(sweep: $0.sweep, way: .asSheWalks, depth: $0.depth)
    }
    for shift in [CatTurn.Offset.zero] + steps() where canStep(from: at, by: shift) {
      var clear: [(sweep: Double, poses: [CatTurn.Pose])] = []
      for sweep in [short, long] {
        let poses = CatTurn.spotPoses(at: at, yaw: yaw, sweep: sweep, shift: shift, to: target)
        let depth = depth(along: poses, outline, bound: best?.depth ?? .infinity)
        if depth == 0 { clear.append((sweep, poses)) }
        if depth < best?.depth ?? .infinity {
          best = CatTurn(sweep: sweep, way: .onTheSpot(shift: shift), depth: depth)
        }
      }
      let chosen = behind ? roomiest(clear, outline) : clear.first?.sweep
      if let chosen { return CatTurn(sweep: chosen, way: .onTheSpot(shift: shift), depth: 0) }
    }
    return best ?? CatTurn(sweep: short, way: .onTheSpot(shift: .zero), depth: .infinity)
  }

  /// Every step away `turn` tries, nearest first.
  private func steps() -> [CatTurn.Offset] {
    CatTurn.shifts.flatMap { distance in
      (0..<CatTurn.shiftDirections).map { direction in
        let angle = Double(direction) * 2 * .pi / Double(CatTurn.shiftDirections)
        return CatTurn.Offset(x: distance * cos(angle), z: distance * sin(angle))
      }
    }
  }

  /// Of `ways`, the sweep of the one that keeps furthest from the pieces and walls; with about as
  /// much room either way, the turn to her left, so the side holds on either side of straight
  /// behind.
  private func roomiest(
    _ ways: [(sweep: Double, poses: [CatTurn.Pose])], _ outline: [Point]
  ) -> Double? {
    let rooms = ways.map { (sweep: $0.sweep, room: clearance(along: $0.poses, outline)) }
    guard let most = rooms.map(\.room).max() else { return nil }
    let roomy = rooms.filter { most - $0.room < CatTurn.sameRoom }
    return roomy.max { $0.sweep < $1.sweep }?.sweep
  }

  /// Whether a step by `shift` keeps her middle off every piece and inside the walls.
  private func canStep(from at: Point, by shift: CatTurn.Offset) -> Bool {
    let to: Point = (at.x + shift.x, at.z + shift.z)
    return wallDepth(of: to) == 0 && !crossesPiece(from: at, to: to)
      && distanceToPiece(from: to) > 0
  }

  /// How much deeper any point of `outline` gets into a piece or past a wall along `poses` than it
  /// is at the first pose or the last. Infinity as soon as it is past `bound`, since a caller looking
  /// for the shallowest way has no use for the exact depth of one deeper than it has.
  func depth(
    along poses: [CatTurn.Pose], _ outline: [Point], bound: Double = .infinity
  ) -> Double {
    guard let start = poses.first, let end = poses.last else { return 0 }
    let near = spans(around: poses, outline)
    // A brush within `CatTurn.brush` counts as clear, so a bound below it would call a clear way deep.
    let giveUp = max(bound, CatTurn.brush)
    var beyond = 0.0
    for body in outline {
      let first = pointDepth(CatTurn.place(body, at: start.at, yaw: start.yaw), near)
      let last = pointDepth(CatTurn.place(body, at: end.at, yaw: end.yaw), near)
      let already = max(first, last)
      var deepest = already
      for pose in poses {
        deepest = max(deepest, pointDepth(CatTurn.place(body, at: pose.at, yaw: pose.yaw), near))
        if deepest - already > giveUp { return .infinity }
      }
      beyond = max(beyond, deepest - already)
    }
    return beyond > CatTurn.brush ? beyond : 0
  }

  /// The pieces any point of `outline` can reach along `poses`.
  private func spans(around poses: [CatTurn.Pose], _ outline: [Point]) -> [Span] {
    let reach = outline.map { hypot($0.x, $0.z) }.max() ?? 0
    var low = (x: Double.infinity, z: Double.infinity)
    var high = (x: -Double.infinity, z: -Double.infinity)
    for pose in poses {
      low = (min(low.x, pose.at.x - reach), min(low.z, pose.at.z - reach))
      high = (max(high.x, pose.at.x + reach), max(high.z, pose.at.z + reach))
    }
    return spans(from: low, to: high)
  }

  /// Metres from the nearest piece or wall to the nearest point of her along `poses`.
  func clearance(along poses: [CatTurn.Pose], _ outline: [Point]) -> Double {
    var nearest = Double.infinity
    for pose in poses {
      for body in outline {
        let point = CatTurn.place(body, at: pose.at, yaw: pose.yaw)
        nearest = min(
          nearest, distanceToPiece(from: point), Self.wall - max(abs(point.x), abs(point.z)))
      }
    }
    return nearest
  }

  private func pointDepth(_ point: Point, _ near: [Span]) -> Double {
    max(Self.depth(of: point, in: near), wallDepth(of: point))
  }

  private func wallDepth(of point: Point) -> Double {
    max(0, max(abs(point.x), abs(point.z)) - Self.wall)
  }
}
