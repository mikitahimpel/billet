import DecorInterface
import Foundation
import Pet
import simd

/// Where she passed through something: one stretch of frames in one part of one step of a tour.
struct SweepEvent: Codable {
  var layout: String
  var lively: String
  /// The step of the tour, such as "home → sill" or "at sill: loaf".
  var scenario: String
  /// The part of the step: set-off, walk, jump up, jump down, hop, arrival, or the pose or move on the spot.
  var phase: String
  var piece: String
  /// The deepest point of hers inside it, metres.
  var depth: Float
  /// The deepest point of hers inside it that is not of her underside, in frames with at least
  /// `SweepCheck.fewestPoints` such points; 0 when only her paws or belly went in (sunk deeper than she may).
  var bodyDepth: Float?
  /// How long she was through it by more than `SweepCheck.through`, seconds.
  var duration: Float
  /// The most of her sampled points that were through it in one frame.
  var points: Int
  /// Seconds into the tour of the deepest frame, and that frame's index, to play it again.
  var time: Float
  var frame: Int
  /// Seconds into its step of the deepest frame.
  var stepTime: Float
  var step: Int
  /// How often the app sends her through this step, per hour the room is open.
  var perHour: Double
}

/// The rule that tells her resting on something from going through it.
enum SweepCheck {
  /// A point deeper than this inside a solid counts, as in the harness's other numbers.
  static let through: Float = 0.005
  /// A frame is through a solid only with at least this many points through it: one stray splat of fur is not.
  static let fewestPoints = 3
  /// A paw or the belly may sink this far into the top of what she stands or lies on: a soft cushion, the
  /// fur under her paws, the splats' own spread.
  static let sink: Float = 0.015
  /// Her underside: the splats in the lowest part of each body as it rests, the paws standing and sitting, the
  /// belly and flank lying.
  static let undersideShare: Float = 0.2
  /// Every so many of her opaque splats are checked.
  static let every = 3
}

/// Plays one room's tour on her real skinned splats and finds every stretch where she is through something.
final class SweepRun {
  struct Frame {
    var step: Int
    var at: SIMD3<Float>
    /// Per obstacle she was through in this frame: its index, the deepest point and how many points.
    var through: [(obstacle: Int, depth: Float, points: Int, bodyDepth: Float)]
  }

  let layout: SweepLayout
  let lively: UInt64?
  let visits: HomeVisits
  let tour: SweepTour
  let obstacles: [Obstacle]
  private let resources: URL
  private(set) var frames: [Frame] = []
  private(set) var stepStarts: [Int] = []
  /// Seconds no step may outlast: a walk that never ends is reported, not waited on.
  static let longestStep: Float = 40
  static let dt: Float = 1 / 60
  private static let roomDirection = SIMD3<Float>(1, 0.82, 1)

  init?(_ layout: SweepLayout, lively: UInt64?, resources: URL, cache: SolidCache) {
    guard let visits = HomeVisits(layout.layout) else { return nil }
    self.layout = layout
    self.lively = lively
    self.visits = visits
    self.resources = resources
    tour = SweepTour(spots: Set(visits.spots.keys))
    obstacles = layout.layout.obstacles(cache)
  }

  /// Plays the tour; `watch` sees every frame with the stage, the step and her checked points, to draw it.
  func play(
    until lastStep: Int? = nil,
    watch: ((Stage, Int, [(point: SIMD3<Float>, through: Bool)]) -> Void)? = nil
  ) throws {
    let stage = try Stage(resources: resources, at: visits.bed.origin, yaw: visits.bed.yaw, lyingBodies: true)
    stage.walker.liven(seed: lively)
    stage.walker.avoid = layout.layout.occupancy()
    // DioramaScene.arrange: in the room's own bed she settles onto its dish.
    let ownBed = layout.layout.catHome()?.item == "base-donutbed"
    stage.walker.homeNestle = ownBed ? HomeCatAnchors.bedNestle : 0
    stage.walker.homeBed = layout.layout.catHome()?.item
    if lively != nil {
      // CatDirector.liven: the places she may look at, by how much she cares for each.
      stage.walker.interests = visits.spots.compactMap { spot, destination in
        destination.path.last.map { (spot.rawValue, $0.at, Float(spot == .sill || spot == .windowSeat ? 0.5 : 0.3)) }
      }
    }
    frames = []
    stepStarts = []
    for (index, step) in tour.steps.enumerated() {
      if let lastStep, index > lastStep { break }
      stepStarts.append(frames.count)
      start(step, on: stage)
      var seconds: Float = 0
      // Every step lets her settle: a second after she stops, three in a pose that takes its time.
      let after: Float = if case .settle = step { 3 } else { 1 }
      var still: Float = 0
      while still < after, seconds < Self.longestStep {
        frame(stage, step: index, watch: watch)
        seconds += Self.dt
        still = stage.walker.moving ? 0 : still + Self.dt
      }
    }
  }

  private func start(_ step: SweepTour.Step, on stage: Stage) {
    let walker = stage.walker
    switch step {
    case .go(_, let to):
      walker.go(to: to == .home ? nil : visits.spots[to])
    case .settle(let pose, _):
      walker.settle(pose)
    case .act(let act, _):
      switch act {
      case .pounce: walker.hop()
      case .spin: walker.spin()
      case .pats: walker.pats()
      case .crouch: walker.crouch()
      default: break
      }
    }
  }

  private func frame(
    _ stage: Stage, step: Int, watch: ((Stage, Int, [(point: SIMD3<Float>, through: Bool)]) -> Void)?
  ) {
    stage.watch(from: Self.roomDirection)
    stage.walker.update(Self.dt)
    // The room raises her onto the top of the rug under her (`CatRoom.standOnRug`); here at once, not eased.
    let raise = rugRaise(under: stage.group.position)
    let origin = stage.group.position + [0, raise, 0]
    var deepest: [Int: (depth: Float, points: Int, bodyDepth: Float, bodyPoints: Int)] = [:]
    var checked: [(point: SIMD3<Float>, through: Bool)] = []
    for (drawn, underside) in stage.sweepPoints(every: SweepCheck.every, resources: resources) {
      let point = drawn + [0, raise, 0]
      var isThrough = false
      for (index, obstacle) in obstacles.enumerated() {
        guard let hit = obstacle.probe(point), hit.depth > SweepCheck.through else { continue }
        // Resting on it: an underside point a little into the top of what it is in, with her standing on that
        // top and not walking under or through it.
        let top = point.y + hit.toTop
        if underside, hit.toTop <= SweepCheck.sink, origin.y >= top - SweepCheck.sink { continue }
        isThrough = true
        var was = deepest[index] ?? (0, 0, 0, 0)
        was.depth = max(was.depth, hit.depth)
        was.points += 1
        if !underside {
          was.bodyDepth = max(was.bodyDepth, hit.depth)
          was.bodyPoints += 1
        }
        deepest[index] = was
      }
      if watch != nil { checked.append((point, isThrough)) }
    }
    let through = deepest.filter { $0.value.points >= SweepCheck.fewestPoints }
      .map { key, value in
        let body = value.bodyPoints >= SweepCheck.fewestPoints ? value.bodyDepth : 0
        return (obstacle: key, depth: value.depth, points: value.points, bodyDepth: body)
      }
    frames.append(Frame(step: step, at: origin, through: through))
    watch?(stage, step, checked)
  }

  /// No rug in the shop is thicker; a deeper top is a piece she stands beside, not on.
  static let thickestRug: Float = 0.03

  /// How far the top of a flat piece (a rug) under `origin` is above it, when she stands no higher than that top.
  private func rugRaise(under origin: SIMD3<Float>) -> Float {
    var raise: Float = 0
    for obstacle in obstacles where obstacle.flat {
      guard let hit = obstacle.probe(origin), hit.toTop <= Self.thickestRug else { continue }
      raise = max(raise, hit.toTop)
    }
    return raise
  }

  /// The stretches she was through something, a step's part at a time, with how often the app gets there.
  func events(_ frequency: Frequency) -> [SweepEvent] {
    var events: [SweepEvent] = []
    for (index, step) in tour.steps.enumerated() where index < stepStarts.count {
      let start = stepStarts[index]
      let end = index + 1 < stepStarts.count ? stepStarts[index + 1] : frames.count
      let phases = Self.phases(step, frames[start..<end].map(\.at))
      var open: [String: SweepEvent] = [:]
      for (offset, frame) in frames[start..<end].enumerated() {
        for hit in frame.through {
          let piece = obstacles[hit.obstacle].name
          let key = "\(piece)|\(phases[offset])"
          var event =
            open[key]
            ?? SweepEvent(
              layout: layout.name, lively: lively.map { "seed \($0)" } ?? "off", scenario: step.label,
              phase: phases[offset], piece: piece, depth: 0, bodyDepth: 0, duration: 0, points: 0, time: 0, frame: 0,
              stepTime: 0, step: index, perHour: Self.perHour(step, frequency))
          event.duration += Self.dt
          event.points = max(event.points, hit.points)
          event.bodyDepth = max(event.bodyDepth ?? 0, hit.bodyDepth)
          if hit.depth > event.depth {
            event.depth = hit.depth
            event.frame = start + offset
            event.time = Float(start + offset) * Self.dt
            event.stepTime = Float(offset) * Self.dt
          }
          open[key] = event
        }
      }
      events += open.values.sorted { $0.depth > $1.depth }
    }
    return events
  }

  private static func perHour(_ step: SweepTour.Step, _ frequency: Frequency) -> Double {
    switch step {
    case .go(let from, let to): frequency.trip(from, to)
    case .settle(let pose, let at): frequency.rest(pose, at: at)
    case .act(let act, let at): frequency.act(act, at: at)
    }
  }

  /// Splits a walk into its parts by how her origin moves: before she first travels is the set-off (getting up,
  /// the turn), after she last travels the arrival (the turn, sitting down); between, a stretch rising or falling
  /// is a jump, the rest walking. A step on the spot is one part, named after the step.
  static func phases(_ step: SweepTour.Step, _ path: [SIMD3<Float>]) -> [String] {
    guard case .go = step else {
      let name =
        switch step {
        case .settle(let pose, _): "\(pose)"
        case .act(let act, _): "\(act)"
        case .go: ""
        }
      return Array(repeating: name, count: path.count)
    }
    // Metres a frame: her slowest walk covers more, standing still and swaying less.
    let travel: Float = 0.02 * dt
    let rise: Float = 0.05 * dt
    var moves = [Bool](repeating: false, count: path.count)
    var airborne = [Bool](repeating: false, count: path.count)
    for i in 1..<max(path.count, 1) {
      let d = path[i] - path[i - 1]
      moves[i] = simd_length(SIMD2(d.x, d.z)) > travel || abs(d.y) > rise
      airborne[i] = abs(d.y) > rise
    }
    guard let first = moves.firstIndex(of: true), let last = moves.lastIndex(of: true) else {
      return Array(repeating: "set-off", count: path.count)
    }
    // A jump's few level frames at its top still belong to it.
    let bridge = 6
    var names = [String](repeating: "walk", count: path.count)
    var i = first
    while i <= last {
      guard airborne[i] else {
        i += 1
        continue
      }
      var j = i
      while j + 1 <= last, airborne[(j + 1)...min(j + bridge, last)].contains(true) { j += 1 }
      let climb = path[j].y - path[max(i - 1, 0)].y
      let name = climb > 0.03 ? "jump up" : climb < -0.03 ? "jump down" : "hop"
      for k in i...j { names[k] = name }
      i = j + 1
    }
    for k in 0..<first { names[k] = "set-off" }
    for k in (last + 1)..<path.count { names[k] = "arrival" }
    return names
  }
}

extension Stage {
  /// Every `every`th of her opaque splats as the last skinning pass posed them, in the room, each with whether it
  /// is of her underside (`SweepCheck.undersideShare`).
  func sweepPoints(every: Int, resources: URL) -> [(SIMD3<Float>, Bool)] {
    var points: [(SIMD3<Float>, Bool)] = []
    for (body, toWorld) in shown {
      body.settle()
      let underside = Underside.mask(body.name, resources: resources)
      // Her one body's splats take 12 floats in `moving` (their log scale too), the others 8.
      let floats = body.stride
      let moving = body.moving.contents().bindMemory(to: Float.self, capacity: floats * body.count)
      let still = body.still.contents().bindMemory(to: Float.self, capacity: 8 * body.count)
      // The fourth still value is the splat's opacity before its sigmoid: above 0 it is more than half opaque.
      for i in stride(from: 0, to: body.count, by: every) where still[8 * i + 3] > 0 {
        let at = toWorld * SIMD4(moving[floats * i], moving[floats * i + 1], moving[floats * i + 2], 1)
        points.append(([at.x, at.y, at.z], i < underside.count && underside[i]))
      }
    }
    return points
  }
}

/// Which splats of a body are its underside, by their height in the body's own splat file.
enum Underside {
  nonisolated(unsafe) private static var masks: [String: [Bool]] = [:]

  static func mask(_ name: String, resources: URL) -> [Bool] {
    if let found = masks[name] { return found }
    guard let bundle = Bundle(url: resources), let file = try? SplatLoader.read(named: name, in: bundle) else {
      return []
    }
    let heights = (0..<file.count).map { file.moving[8 * $0 + 1] }
    let low = heights.min() ?? 0
    let high = heights.max() ?? 0
    let line = low + SweepCheck.undersideShare * (high - low)
    let mask = heights.map { $0 <= line }
    masks[name] = mask
    return mask
  }
}
