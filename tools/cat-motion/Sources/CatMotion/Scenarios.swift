import DecorInterface
import Foundation
import simd

/// A fixed set of moves, the same every run, played from sitting at `home` facing `yaw`.
struct Scenario {
  enum Cue {
    case act(String, (Stage) -> Void)
    case wait(Float)
    /// Until she has finished what she was told to do.
    case untilStill
    /// Called every frame for so many seconds, with the seconds gone.
    case each(Float, (Stage, Float) -> Void)
  }

  /// A box she jumps onto, for the picture: centre of its top and its half width.
  struct Box {
    let top: SIMD3<Float>
    let half: Float
  }

  /// Something solid in the air or on a wall, such as a shelf: a box by its centre and half sizes.
  struct Solid {
    let name: String
    let center: SIMD3<Float>
    let half: SIMD3<Float>

    /// How deep `point` is inside, in room units; 0 outside.
    func depth(of point: SIMD3<Float>) -> Float {
      let inside = half - simd_abs(point - center)
      return max(0, min(inside.x, inside.y, inside.z))
    }
  }

  let name: String
  let home: SIMD3<Float>
  let yaw: Float
  var lyingBodies = true
  var boxes: [Box] = []
  /// What her whole body must keep out of, in the air as well as on the floor.
  var solids: [Solid] = []
  /// What stands in the room for her to look at.
  var interests: [(id: String, at: SIMD3<Float>, weight: Float)] = []
  /// The room's pieces as the player stood them: she goes round them, and the picture and the numbers have them.
  var layout: DecorLayout?
  /// What the room view looks at, and how many pixels a room unit takes in it.
  let focus: SIMD3<Float>
  var zoom: Float = 520
  let cues: [Cue]
}

private func facing(_ dx: Float, _ dz: Float) -> Float { atan2(-dx, -dz) }

/// A piece's floor space, for the picture and to tell when she is inside it.
struct Footprint {
  let item: String
  let center: SIMD2<Float>
  let half: SIMD2<Float>
  let height: Float

  /// How deep `point` is inside, in room units; 0 outside.
  func depth(of point: SIMD2<Float>) -> Float {
    let inside = half - simd_abs(point - center)
    return max(0, min(inside.x, inside.y))
  }
}

extension DecorLayout {
  /// What stands on the Home room's floor, rugs left out.
  var footprints: [Footprint] {
    allPlacements(in: .home).compactMap { placement in
      guard placement.surface == .floor, let item = DecorItem.item(shopID: placement.item), !item.isFlat else {
        return nil
      }
      let size = DecorLayout.footprint(of: item, eighthTurns: placement.eighthTurns)
      return Footprint(
        item: item.id,
        center: [Float(DecorGrid.metres(placement.u)), Float(DecorGrid.metres(placement.v))],
        half: [Float(size.width / 2), Float(size.depth / 2)], height: Float(item.height))
    }
  }
}
private let east = facing(1, 0)

extension Scenario {
  private static func go(_ label: String, _ path: [CatWalker.Waypoint], rest: Float) -> Cue {
    .act(label) { $0.walker.go(to: .init(id: label, path: path, rest: rest)) }
  }

  /// The laser dot's way across the floor: off round the obstacle, back across, then a rest for the pounce.
  private static func dot(_ t: Float) -> SIMD3<Float> {
    let keys: [(Float, SIMD2<Float>)] = [
      (0, [-0.1, 0.1]), (0.6, [-0.1, 0.1]), (2.2, [0.3, -0.25]), (3.2, [0.3, 0.2]), (4.6, [-0.3, 0.25]),
      (5.6, [-0.05, -0.2]), (6.6, [0.2, 0.05]), (9, [0.2, 0.05]),
    ]
    let next = keys.firstIndex { $0.0 > t } ?? keys.count - 1
    let (a, b) = (keys[max(next - 1, 0)], keys[next])
    let u = min(max((t - a.0) / max(b.0 - a.0, 1e-3), 0), 1)
    let p = a.1 + (b.1 - a.1) * (u * u * (3 - 2 * u))
    return [p.x, 0, p.y]
  }

  private static let length: Float = 0.2

  private static let room: [(id: String, at: SIMD3<Float>, weight: Float)] = [
    ("sill", [-0.5, 0.45, -0.6], 0.5), ("ball", [0.35, 0.02, 0.4], 0.3), ("bowl", [-0.45, 0, 0.35], 0.3),
  ]

  /// Where whoever watches is after turning the room by `angle` about her.
  private static func orbit(_ angle: Float) -> SIMD3<Float> {
    simd_quatf(angle: angle, axis: [0, 1, 0]).act([1, 0.82, 1])
  }

  /// The laser game's rule for her, as `LaserStage` has it; `chasing` off is the rule it had before, a trip to
  /// the dot each time she is free and it is far.
  private static func laser(_ name: String, chasing: Bool) -> Scenario {
    var still: Float = 0
    var last = SIMD3<Float>.zero
    var sent = 0
    return Scenario(
      name: name, home: [-0.3, 0, -0.1], yaw: east, focus: [0, 0.08, 0],
      cues: [
        .act("laser") {
          $0.walker.pace = .eager
          $0.walker.keepOut = ([0.08, -0.05], 0.09)
        },
        .each(10) { stage, t in
          let dot = dot(t)
          stage.dot = dot
          still = simd_distance(dot, last) / (1 / 60) < 0.03 ? still + 1 / 60 : 0
          last = dot
          let at = stage.walker.at
          let gap = simd_distance(dot, at)
          let short = min(0.3 * length, gap * 0.9)
          let stop = gap > 0.001 ? dot + (at - dot) / gap * short : dot
          if chasing {
            if gap > (stage.walker.moving ? 0.35 : 0.5) * length {
              stage.walker.chase(stop, id: "laser")
            } else if !stage.walker.moving, still > 0.25, sent == 0 {
              sent = 1
              stage.walker.pounce(on: stop, id: "laser")
            }
          } else if !stage.walker.moving, gap > 0.62 * length || still > 0.25 && sent == 0 {
            if gap <= 0.62 * length { sent = 1 } else { sent -= 1 }
            stage.walker.go(
              to: .init(
                id: "laser\(sent)", path: [.init(at: stop, move: .jump)], rest: facing(dot.x - at.x, dot.z - at.z),
                play: gap <= 0.62 * length))
          }
        },
        .untilStill, .wait(2),
      ])
  }

  private static let floor: Float = 0.023

  private static func floored(_ point: Occupancy.Point) -> SIMD3<Float> { [Float(point.x), floor, Float(point.z)] }

  /// The Home room as the player arranged it, her bed left out: she starts on the floor beside where it stands, goes
  /// where `way` leads, on to the open floor nearest `far` and back.
  private static func room(
    _ name: String, _ layout: DecorLayout, far: SIMD2<Float>, way: (path: [CatWalker.Waypoint], rest: Float)
  ) -> Scenario {
    let open = layout.occupancy().nearestFree(to: (Double(far.x), Double(far.y))) ?? (0, 0.45)
    return Scenario(
      name: name, home: floored(layout.spawnSpot()), yaw: facing(0, 1), layout: layout, focus: [0, 0.12, 0],
      zoom: 400,
      cues: [
        .wait(1),
        go("to the piece", way.path, rest: way.rest),
        .untilStill, .wait(1.5),
        go("past it", [.init(at: floored(open))], rest: facing(0, 1)),
        .untilStill, .wait(1),
        .act("home") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ])
  }

  /// To the floor beside the piece she uses for `use`, and up onto it when it is a seat, as the room plans it.
  private static func way(to use: CatUse, in layout: DecorLayout) -> (path: [CatWalker.Waypoint], rest: Float) {
    guard let plan = layout.catSpots().first(where: { $0.use == use }), let placement = layout.placement(of: plan.item)
    else { return ([], 0) }
    var path = [CatWalker.Waypoint(at: floored(plan.approach))]
    if let top = plan.top {
      path.append(.init(at: [Float(top.point.x), 0.014 + Float(top.height), Float(top.point.z)], move: .jump))
    }
    let toPiece = facing(
      Float(DecorGrid.metres(placement.u) - plan.approach.x), Float(DecorGrid.metres(placement.v) - plan.approach.z))
    return (path, toPiece)
  }

  /// To the ball on the rug: a pounce from beside her bed while it lies near with nothing between, else a walk.
  private static func wayToTheBall(in layout: DecorLayout) -> (path: [CatWalker.Waypoint], rest: Float) {
    guard let ball = layout.visitStop("ball") else { return ([], 0) }
    let spawn = layout.spawnSpot()
    let pounces = layout.canHop(from: spawn, to: ball)
    return (
      [.init(at: floored(ball), move: pounces ? .jump : .walk)],
      facing(Float(ball.x - spawn.x), Float(ball.z - spawn.z))
    )
  }

  /// To the floor beside the cat tree and up onto its top.
  private static func wayUpTheTree(in layout: DecorLayout) -> (path: [CatWalker.Waypoint], rest: Float) {
    guard let foot = layout.anchors().first, let tree = layout.placement(of: "base-cattree") else { return ([], 0) }
    let top: SIMD3<Float> = [Float(DecorGrid.metres(tree.u)), 0.396, Float(DecorGrid.metres(tree.v))]
    return ([.init(at: takeoff(onto: top, near: foot, in: layout)), .init(at: top, move: .jump)], 0.75 + .pi)
  }

  /// Where she takes off for `top`, as the room picks it (DioramaScene.takeoff): the stop near `near` whose jumps
  /// go least deep through what stands there, `near` itself when there is none.
  private static func takeoff(onto top: SIMD3<Float>, near: Occupancy.Point, in layout: DecorLayout) -> SIMD3<Float> {
    // CAT_OLD_TAKEOFF=1 takes off from `near` as the room did before it checked the jump, to compare.
    if ProcessInfo.processInfo.environment["CAT_OLD_TAKEOFF"] != nil { return floored(near) }
    let found = layout.takeoff(
      onto: (Double(top.x), Double(top.y), Double(top.z)), near: near, walkFrom: layout.spawnSpot(),
      floor: Double(floor), floorTop: 0.014, scale: Double(Stage.scale))
    return floored(found?.point ?? near)
  }

  /// The post stood on the open floor before the window seat, she on one side of it and sent to the other: the
  /// straight walk there and back goes through the post, so any way she takes has to go round it.
  private static func acrossThePost() -> Scenario {
    let layout = placed("scratchpost", u: -1, v: 7)
    let occupancy = layout.occupancy()
    let start = occupancy.nearestFree(to: (0.15, 0.3)) ?? (0, 0.45)
    let far = occupancy.nearestFree(to: (-0.22, 0.38)) ?? (0, 0.45)
    let from = SIMD2(Float(start.x), Float(start.z))
    let to = SIMD2(Float(far.x), Float(far.z))
    let post = layout.footprints.first { $0.item == "scratchpost" }
    let crosses = (0...100).contains { i in (post?.depth(of: from + (to - from) * Float(i) / 100) ?? 0) > 0.02 }
    precondition(crosses, "the straight walk past the post must go through it")
    return Scenario(
      name: "post-in-the-way", home: floored(start), yaw: facing(0, -1), layout: layout, focus: [0, 0.12, 0.2],
      zoom: 400,
      cues: [
        .wait(1),
        // Seated facing the window, the way home is about straight behind her, between the post and the
        // nightstand: the side she comes round to decides whether she swings into the post.
        go("beyond the post", [.init(at: floored(far))], rest: facing(0, 1)),
        .untilStill, .wait(1.5),
        .act("arrived") { print("post-in-the-way: \($0.walker.place ?? "home") at \($0.walker.at)") },
        .act("back") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
        .act("at home") { print("post-in-the-way: \($0.walker.place ?? "home") at \($0.walker.at)") },
      ])
  }

  /// The walls' insides as solids: the back wall at z -0.5 and the left wall at x -0.5.
  private static let walls: [Solid] = [
    Solid(name: "back wall", center: [0, 0.5, -0.6], half: [1, 1, 0.1]),
    Solid(name: "left wall", center: [-0.6, 0.5, 0], half: [0.1, 1, 1]),
  ]

  /// Up onto the Home window seat and down again as the room sends her (DioramaScene.arrange): from beside her
  /// bed along the floor to the seat's stop, a jump up onto its cushion, and a jump straight back down to beside
  /// her bed. The seat is a board on two corbels with an apron under its nose, open to the floor beneath.
  private static func windowSeat(_ name: String, _ layout: DecorLayout) -> Scenario {
    let id = "base-windowseat"
    guard let base = DecorItem.item(shopID: id)?.base, let placement = layout.placement(of: id),
      let stop = layout.visitStop("sill")
    else { return Scenario(name: name, home: .zero, yaw: 0, focus: .zero, cues: []) }
    let home = SIMD2(Float(DecorGrid.metres(base.u)), Float(DecorGrid.metres(base.v)))
    let now = SIMD2(Float(DecorGrid.metres(placement.u)), Float(DecorGrid.metres(placement.v)))
    let yaw = Float(placement.angle)
    let quarter = abs(sin(yaw)) > 0.5
    func map(_ point: SIMD3<Float>) -> SIMD3<Float> {
      let local = SIMD2(point.x, point.z) - home
      let at = now + SIMD2(local.x * cos(yaw) + local.y * sin(yaw), -local.x * sin(yaw) + local.y * cos(yaw))
      return [at.x, point.y, at.y]
    }
    func part(_ name: String, _ size: SIMD3<Float>, _ center: SIMD3<Float>) -> Solid {
      let half = size / 2
      return Solid(name: name, center: map(center), half: quarter ? [half.z, half.y, half.x] : half)
    }
    // Tools/make_room.py, window_seat().
    let seat = [
      part("window seat board", [0.19, 0.022, 0.42], [-0.41, 0.262, 0]),
      part("window seat apron", [0.024, 0.034, 0.4], [-0.322, 0.238, 0]),
      part("window seat corbel", [0.07, 0.05, 0.022], [-0.465, 0.226, -0.15]),
      part("window seat corbel", [0.07, 0.05, 0.022], [-0.465, 0.226, 0.15]),
    ]
    let spawn = floored(layout.spawnSpot())
    let landing = map(HomeCatAnchors.windowSeatTop)
    let up: [CatWalker.Waypoint] = [
      .init(at: takeoff(onto: landing, near: stop, in: layout)), .init(at: landing, move: .jump),
    ]
    return Scenario(
      name: name, home: spawn, yaw: facing(0, 1), solids: seat + walls, layout: layout,
      focus: [-0.25, 0.15, 0], zoom: 520,
      cues: [
        .wait(1),
        go("up to the window seat", up, rest: 0.75 + .pi + yaw),
        .untilStill, .wait(1.5),
        go("down from the window seat", [.init(at: spawn, move: .jump)], rest: facing(0, 1)),
        .untilStill, .wait(1),
      ])
  }

  /// The Bedroom's way up to the sill as CityRoomScene.catPlan has it, the bed where it comes: from the floor in
  /// front of the bed up onto the bed, from the bed up onto the sill, and the same way back down. The sill is a
  /// board with a rounded nose, an apron and two corbels on the window wall, open beneath.
  private static func bedroomSill() -> Scenario {
    let floor: Float = 0.014
    // CityLayout.bed, where it comes.
    let bed = SIMD2<Float>(0.06, -0.17)
    let front: SIMD3<Float> = [bed.x + 0.1, floor, bed.y + 0.24]
    let onBed: SIMD3<Float> = [bed.x + 0.09, floor + 0.19, bed.y]
    let sillTop: Float = 0.28 + 0.0125
    let sill: SIMD3<Float> = [0.25, sillTop, -0.44]
    let width: Float = 0.8
    // CityRoomScene.buildWindow, the sill under the opening (bottom 0.28).
    let parts = [
      Solid(name: "bedroom sill", center: [0, 0.28, -0.44], half: [(width + 0.08) / 2, 0.0125, 0.07]),
      Solid(name: "bedroom sill apron", center: [0, 0.28 - 0.029, -0.382], half: [(width + 0.04) / 2, 0.017, 0.012]),
      Solid(
        name: "bedroom sill corbel", center: [-width / 2 - 0.03, 0.28 - 0.037, -0.465], half: [0.011, 0.025, 0.035]),
      Solid(
        name: "bedroom sill corbel", center: [width / 2 + 0.03, 0.28 - 0.037, -0.465], half: [0.011, 0.025, 0.035]),
      Solid(name: "bedroom nightstand", center: [-0.415, (0.014 + 0.29) / 2, -0.17], half: [0.067, 0.138, 0.067]),
    ]
    return Scenario(
      // The window's opening is cut into the back wall over the sill, so of the walls only the left one counts.
      name: "bedroom-sill", home: front, yaw: facing(0, -1), solids: parts + walls.filter { $0.name == "left wall" },
      focus: [0.15, 0.15, -0.2],
      zoom: 520,
      cues: [
        .wait(1),
        go("up onto the bed and the sill", [.init(at: onBed, move: .jump), .init(at: sill, move: .jump)],
           rest: .pi + 0.55),
        .untilStill, .wait(1.5),
        go("down over the bed", [.init(at: onBed, move: .jump), .init(at: front, move: .jump)], rest: .pi + 0.75),
        .untilStill, .wait(1),
      ])
  }

  /// The cat tree where it comes (Tools/make_room.py, cat_tree()): its base, its post and its top platform, the
  /// round platform as the square inside it.
  private static let treeParts: [Solid] = {
    let at = SIMD2<Float>(0.36, -0.36)
    let floor: Float = 0.014
    let platform = 0.1 * Float(2).squareRoot() / 2
    return [
      Solid(name: "tree base", center: [at.x, floor + 0.015, at.y], half: [0.1, 0.015, 0.1]),
      Solid(name: "tree post", center: [at.x, floor + 0.18, at.y], half: [0.03, 0.16, 0.03]),
      Solid(name: "tree platform", center: [at.x, floor + 0.35, at.y], half: [platform, 0.015, platform]),
    ]
  }()

  private static func withSolids(_ scenario: Scenario, _ solids: [Solid]) -> Scenario {
    var scenario = scenario
    scenario.solids = solids + walls
    return scenario
  }

  private static func placed(_ item: String, u: Int, v: Int, eighthTurns: Int = 0) -> DecorLayout {
    DecorLayout().putting(Placement(item: item, surface: .floor, u: u, v: v, eighthTurns: eighthTurns))
  }

  static let all: [Scenario] = [
    windowSeat("window-seat", DecorLayout()),
    windowSeat("window-seat-forward", placed("base-windowseat", u: -8, v: 4)),
    windowSeat("window-seat-back", placed("base-windowseat", u: -8, v: -4)),
    bedroomSill(),
    withSolids(room("tree", DecorLayout(), far: [-0.2, 0.35], way: wayUpTheTree(in: DecorLayout())), treeParts),
    room(
      "post", placed("scratchpost", u: -1, v: 7), far: [-0.3, 0.3],
      way: way(to: .post, in: placed("scratchpost", u: -1, v: 7))),
    room(
      "post-turned", placed("scratchpost", u: -2, v: 6, eighthTurns: 1), far: [0.3, 0.1],
      way: way(to: .post, in: placed("scratchpost", u: -2, v: 6, eighthTurns: 1))),
    acrossThePost(),
    room(
      "ball-past-the-tree", placed("base-cattree", u: -1, v: 5, eighthTurns: 6), far: [0.3, 0.1],
      way: wayToTheBall(in: placed("base-cattree", u: -1, v: 5, eighthTurns: 6))),
    room(
      "armchair", placed("armchair", u: -1, v: 6), far: [0.3, 0.1], way: way(to: .sofa, in: placed("armchair", u: -1, v: 6))),
    laser("laser", chasing: true),
    laser("laser-trips", chasing: false),
    Scenario(
      name: "sit-walk-sit", home: [-0.25, 0, 0], yaw: east, focus: [0, 0.08, 0],
      cues: [
        .wait(1.5),
        go("walk", [.init(at: [0.25, 0, 0])], rest: east),
        .untilStill, .wait(1.5),
      ]),
    // Her day on her one body: up from a nap and off, the way the app's pose script records it.
    Scenario(
      name: "nap-walk", home: [-0.25, 0, 0], yaw: east, focus: [0, 0.08, 0],
      cues: [
        .wait(1.5),
        .act("loaf") { $0.walker.settle(.loaf) }, .untilStill, .wait(1),
        .act("sleep") { $0.walker.settle(.sleep) }, .untilStill, .wait(1),
        .act("sit") { $0.walker.settle(.sit) }, .untilStill, .wait(1),
        go("walk", [.init(at: [0.25, 0, 0])], rest: east),
        .untilStill, .wait(1.5),
        .act("home") { $0.walker.go(to: nil) }, .untilStill, .wait(1.5),
      ]),
    // Her whole day on her one body, in the order the app's recordings show it: she walks in and sits, lies down,
    // sleeps, gets up, stands and walks away.
    Scenario(
      name: "day", home: [-0.2, 0, 0], yaw: east, focus: [0, 0.08, 0],
      cues: [
        go("off", [.init(at: [0.3, 0, 0])], rest: facing(-1, 0)),
        .untilStill, .wait(1),
        .act("walk in") { $0.walker.go(to: nil) }, .untilStill, .wait(2),
        .act("loaf") { $0.walker.settle(.loaf) }, .wait(6),
        .act("sleep") { $0.walker.settle(.sleep) }, .wait(4.5),
        .act("twitch") { $0.walker.perform(.twitch) }, .wait(3),
        .act("sit") { $0.walker.settle(.sit) }, .wait(3.5),
        go("walk away", [.init(at: [0.3, 0, 0])], rest: east),
        .untilStill, .wait(1.5),
      ]),
    // Up onto a box, a nap there, and down again: getting off from a nap starts with a jump.
    Scenario(
      name: "nap-jump", home: [-0.3, 0, 0], yaw: east, boxes: [.init(top: [0.3, 0.37, 0], half: 0.1)],
      focus: [0, 0.22, 0], zoom: 420,
      cues: [
        .wait(1),
        go("up", [.init(at: [0.05, 0, 0]), .init(at: [0.3, 0.37, 0], move: .jump)], rest: facing(-1, 0.6)),
        .untilStill, .wait(1.5),
        .act("loaf") { $0.walker.settle(.loaf) }, .wait(3),
        .act("sleep") { $0.walker.settle(.sleep) }, .wait(3),
        .act("sit") { $0.walker.settle(.sit) }, .wait(3.5),
        .act("down") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ]),
    // Her one body up on its feet and standing there a while, as when she stops for a look, then down again.
    Scenario(
      name: "stand-idle", home: [0, 0, 0], yaw: facing(0.6, 1), focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        .act("stand") { $0.walker.one?.go(to: CatOneBody.stand) }, .wait(9),
        .act("sit") { $0.walker.one?.go(to: CatOneBody.home) }, .wait(3),
      ]),
    Scenario(
      name: "turn-90", home: [0, 0, -0.1], yaw: east, focus: [0, 0.08, 0.05],
      cues: [
        .wait(1),
        go("turn 90, walk", [.init(at: [0, 0, 0.25])], rest: facing(0, 1)),
        .untilStill, .wait(1),
      ]),
    Scenario(
      name: "turn-180", home: [0.15, 0, 0], yaw: east, focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        go("turn 180, walk", [.init(at: [-0.2, 0, 0])], rest: facing(-1, 0)),
        .untilStill, .wait(1),
      ]),
    // Her habits sitting, each by its MochiOne clip where she has one.
    Scenario(
      name: "habits", home: [0, 0, 0], yaw: facing(0.6, 1), focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        .act("yawn") { $0.walker.perform(.yawn) }, .wait(3.5),
        .act("perk") { $0.walker.perform(.listen) }, .wait(2.5),
        .act("tilt") { $0.walker.perform(.tilt) }, .wait(3),
        .act("flick") { $0.walker.perform(.flick) }, .wait(3),
        .act("slow blink") { $0.walker.perform(.slowBlink) }, .wait(2.5),
        .act("look up") { $0.walker.perform(.lookUp) }, .wait(4.5),
        .act("happy") { $0.walker.play(.happy) }, .wait(3.5),
        .act("grab") { $0.walker.play(.grab) }, .wait(4.5),
        .act("roll over") { $0.walker.play(.rollOver) }, .wait(4.5),
        .act("eat") { _ = $0.walker.eat(rounds: 1) }, .untilStill, .wait(1),
        .act("loaf") { $0.walker.settle(.loaf) }, .wait(6),
        .act("sit") { $0.walker.settle(.sit) }, .wait(3),
      ]),
    // The body clips in the room: a stretch before setting off, a jump up onto the box, and down again home.
    Scenario(
      name: "body-actions", home: [-0.3, 0, 0], yaw: east, boxes: [.init(top: [0.3, 0.37, 0], half: 0.1)],
      focus: [0, 0.22, 0], zoom: 420,
      cues: [
        .wait(1),
        .act("stretch, up") {
          $0.walker.go(
            to: .init(id: "up", path: [.init(at: [0.05, 0, 0]), .init(at: [0.3, 0.37, 0], move: .jump)],
                      rest: facing(-1, 0.6)),
            stretch: true)
        },
        .untilStill, .wait(1.5),
        .act("down") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ]),
    // Up to a tall box she rears up against it, then jumps on; stopping beside it she rubs her side along it.
    Scenario(
      name: "furniture", home: [-0.3, 0, 0.12], yaw: east, boxes: [.init(top: [0.2, 0.37, 0], half: 0.1)],
      focus: [0, 0.2, 0], zoom: 420,
      cues: [
        .act("always") { $0.walker.furnitureChance = 1 },
        .wait(1),
        go("beside", [.init(at: [0.2, 0, 0.17])], rest: east),
        .untilStill, .wait(1),
        go("up", [.init(at: [-0.05, 0, 0]), .init(at: [0.2, 0.37, 0], move: .jump)], rest: facing(-1, 0)),
        .untilStill, .wait(1),
      ]),
    // Clip moves one after another, sitting between them: a swat, a sniff, a crouch and wiggle, a hop, kneading and
    // eating.
    Scenario(
      name: "moves", home: [0, 0, 0], yaw: facing(0.6, 1), focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        .act("bat") { $0.walker.perform(move: .bat) }, .untilStill, .wait(1),
        .act("sniff") { $0.walker.perform(move: .sniff) }, .untilStill, .wait(1),
        .act("crouch wiggle") { $0.walker.perform(move: .crouchWiggle) }, .untilStill, .wait(1),
        .act("hop") { $0.walker.hop() }, .untilStill, .wait(1),
        .act("knead") { $0.walker.perform(move: .knead) }, .untilStill, .wait(1),
        .act("sit") { $0.walker.settle(.sit) }, .untilStill, .wait(1),
        .act("groom") { $0.walker.play(.groom) }, .wait(4.5),
        .act("eat") { _ = $0.walker.eat(rounds: 1) }, .untilStill, .wait(1),
      ]),
    // Her taught tricks: a high five sitting, then up for a play bow and a spin, each sitting again after.
    Scenario(
      name: "tricks", home: [0, 0, 0], yaw: facing(0.6, 1), focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        .act("high five") { $0.walker.pats() }, .untilStill, .wait(1),
        .act("bow") { $0.walker.crouch() }, .untilStill, .wait(1),
        .act("spin") { $0.walker.spin() }, .untilStill, .wait(1),
      ]),
    // A walk round an arc, where she turns as she goes, then back the way she came: her spine bends into the turns.
    Scenario(
      name: "curve", home: [-0.35, 0, 0.1], yaw: facing(0.3, -1), focus: [0, 0.08, 0], zoom: 380,
      cues: [
        .wait(1),
        go("arc", [[-0.25, 0, -0.15], [0, 0, -0.25], [0.25, 0, -0.12], [0.32, 0, 0.12]].map { .init(at: $0) },
           rest: facing(0, 1)),
        .untilStill, .wait(1),
        .act("back") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ]),
    Scenario(
      name: "route", home: [-0.3, 0, -0.15], yaw: east, focus: [-0.05, 0.08, 0.05],
      cues: [
        .wait(1),
        go("two legs", [.init(at: [0.15, 0, -0.15]), .init(at: [0.15, 0, 0.25])], rest: facing(-0.6, 1)),
        .untilStill, .wait(1.5),
        .act("home") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ]),
    Scenario(
      name: "jump", home: [-0.3, 0, 0], yaw: east, boxes: [.init(top: [0.3, 0.37, 0], half: 0.1)],
      focus: [0, 0.22, 0], zoom: 420,
      cues: [
        .wait(1),
        go("up", [.init(at: [0.05, 0, 0]), .init(at: [0.3, 0.37, 0], move: .jump)], rest: facing(-1, 0.6)),
        .untilStill, .wait(1.5),
        .act("down") { $0.walker.go(to: nil) },
        .untilStill, .wait(1),
      ]),
    Scenario(
      name: "lie", home: [0, 0, 0], yaw: facing(-0.5, 1), focus: [0, 0.08, 0],
      cues: [
        .wait(1.5),
        .act("loaf") { $0.walker.settle(.loaf) }, .wait(3),
        .act("sleep") { $0.walker.settle(.sleep) }, .wait(3),
        .act("sit") { $0.walker.settle(.sit) }, .untilStill, .wait(1),
      ]),
    Scenario(
      name: "lie-on-standing", home: [0, 0, 0], yaw: east, lyingBodies: false, focus: [0, 0.08, 0],
      cues: [
        .wait(1.5),
        .act("loaf") { $0.walker.settle(.loaf) }, .untilStill, .wait(2),
        .act("sit") { $0.walker.settle(.sit) }, .untilStill, .wait(1.5),
      ]),
    // A minute and a half of her sitting alone, with what the app would bring her: the partner
    // coming in, whoever watches moving round her twice, a pet.
    Scenario(
      name: "idle", home: [0, 0, 0], yaw: facing(1, 0.4), interests: room, focus: [0, 0.08, 0],
      cues: [
        .wait(20),
        .act("partner") { $0.walker.behavior.perform(.listen) }, .wait(12),
        .each(1.5) { stage, t in stage.viewer = orbit(t / 1.5 * 1.2) },
        .wait(10),
        .each(1.5) { stage, t in stage.viewer = orbit(1.2 - t / 1.5 * 1.2) },
        .wait(12),
        .act("pet") { $0.walker.pet() }, .wait(30),
      ]),
    // Sent across the room and back, as the brain sends her: what she does before she gets up and
    // after she arrives.
    Scenario(
      name: "errand", home: [0.2, 0, -0.15], yaw: facing(1, 0.4), interests: room, focus: [0, 0.08, 0],
      cues: [
        .wait(4),
        go("to the rug", [.init(at: [-0.25, 0, 0.2])], rest: facing(0.6, 1)),
        .untilStill, .wait(5),
        .act("home") { $0.walker.go(to: nil) },
        .untilStill, .wait(4),
      ]),
    // On her feet when the partner comes in, and petted as she stands there: what her tail says.
    Scenario(
      name: "greeting", home: [0.25, 0, -0.15], yaw: facing(1, 0.4), interests: room, focus: [0, 0.08, 0],
      cues: [
        .wait(3),
        go("across", [.init(at: [-0.3, 0, 0.2])], rest: facing(0.6, 1)),
        .wait(3.2),
        .act("partner") {
          $0.walker.behavior.notice(.partner, .heard, bearing: 2, salience: 1, hold: 2.5)
        },
        .untilStill, .wait(6),
        go("near", [.init(at: [-0.1, 0, 0.1])], rest: facing(1, 0.4)),
        .wait(2.4),
        .act("pet") { $0.walker.pet() },
        .untilStill, .wait(4),
      ]),
    Scenario(
      name: "pats", home: [0, 0, 0], yaw: east, focus: [0, 0.08, 0],
      cues: [
        .wait(1),
        .act("pats") { $0.walker.pats() },
        .untilStill, .wait(1),
      ]),
  ]
}
