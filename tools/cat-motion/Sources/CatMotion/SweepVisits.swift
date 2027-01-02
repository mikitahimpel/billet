import DecorInterface
import Foundation
import Pet
import simd

/// The Home room's places for a layout, as the app builds them: where she sits in her bed and every visit the
/// brain can send her on, each a `CatWalker.Destination` with the app's own path.
///
/// Mirrors DioramaScene.arrange (her bed, the tree, the window seat, the ball, the basket) and
/// RoomController+Decor's cat(places:) (the pieces the player stood): those live in the app target, which the
/// harness cannot link, so a change there has to be made here too.
struct HomeVisits {
  /// Where the standing splat's origin goes for the seated one to sit on her bed, and her yaw there.
  let bed: (origin: SIMD3<Float>, yaw: Float)
  /// The brain's places in this room and the way to each, her bed left out.
  let spots: [NookiSpot: CatWalker.Destination]

  private static let catScale: Float = 0.68
  private static let floor: Float = 0.023
  private static let floorTop: Float = 0.014
  private static let restYaw: Float = 0.75 + .pi
  /// Where the standing splat's origin goes for the seated one to sit on the cushion, behind it.
  private static let mount: SIMD3<Float> = [0.01, 0, -0.058]

  /// Nil when the layout leaves her no bed, which the room never allows.
  init?(_ layout: DecorLayout) {
    guard let bed = Self.bed(in: layout) else { return nil }
    self.bed = bed
    var spots = Self.placed(layout)
    for (spot, destination) in Self.ownPieces(layout) { spots[spot] = destination }
    self.spots = spots
  }

  private static func bed(in layout: DecorLayout) -> (origin: SIMD3<Float>, yaw: Float)? {
    guard let home = layout.catHome() else { return nil }
    let seat: SIMD3<Float>
    let yaw: Float
    if let frame = PieceFrame("base-donutbed", in: layout), home.item == "base-donutbed" {
      seat = frame.map(HomeCatAnchors.bedSeat)
      yaw = restYaw + frame.yaw
    } else {
      seat = [Float(home.seat.x), floorTop + Float(home.height), Float(home.seat.z)]
      yaw = home.heading.map(Float.init) ?? restYaw + Float(home.placement.angle)
    }
    // DioramaScene.arrange: on a measured seat point her standing origin goes on it.
    if home.heading != nil, home.item != "base-donutbed" { return (seat, yaw) }
    return (seat - simd_quatf(angle: yaw, axis: [0, 1, 0]).act(mount * catScale), yaw)
  }

  private static func floored(_ point: Occupancy.Point, _ height: Float = floor) -> SIMD3<Float> {
    [Float(point.x), height, Float(point.z)]
  }

  /// DioramaScene.arrange: the room's own pieces, each visit starting with the hop down from her bed.
  private static func ownPieces(_ layout: DecorLayout) -> [NookiSpot: CatWalker.Destination] {
    let from = floored(layout.bedTakeoff())
    var spots: [NookiSpot: CatWalker.Destination] = [:]
    // RoomController+Decor cuts a visit whose piece she cannot get to.
    func open(_ name: String) -> Bool { layout.canVisit(name) }
    if open("ball"), let stop = layout.visitStop("ball") {
      let to = floored(stop)
      let pounces = layout.canHop(from: layout.bedTakeoff(), to: stop)
      spots[.ball] = .init(
        id: "ball", path: [.init(at: from, move: .jump), .init(at: to, move: pounces ? .jump : .walk)],
        rest: restYaw - 0.7, play: true)
    }
    if open("basket"), let stop = layout.visitStop("basket") {
      // DioramaScene.arrange: she looks at the basket left of its middle (`basketLook`).
      let to = floored(stop)
      let middle = PieceFrame("base-basket", in: layout)?.map([0.31, 0, 0.36]) ?? [0.31, 0, 0.36]
      spots[.basket] = .init(
        id: "basket", path: [.init(at: from, move: .jump), .init(at: to)],
        rest: atan2(-(middle.x - to.x), -(middle.z - to.z)), play: true)
    }
    if open("sill"), let seat = PieceFrame("base-windowseat", in: layout), let near = layout.visitStop("sill") {
      let top = seat.map(HomeCatAnchors.windowSeatTop)
      if let takeoff = takeoff(onto: top, near: near, in: layout), takeoff.depth == 0 {
        spots[.sill] = .init(
          id: "sill", path: [.init(at: from, move: .jump), .init(at: takeoff.at), .init(at: top, move: .jump)],
          rest: restYaw + HomeCatAnchors.windowSeatTurn + seat.yaw)
      }
    }
    if let tree = PieceFrame("base-cattree", in: layout), let approach = layout.anchors().first {
      let top = tree.map(HomeCatAnchors.treeTop)
      let foot = takeoff(onto: top, near: approach, in: layout)?.at ?? floored(approach)
      spots[.tree] = .init(
        id: "main", path: [.init(at: from, move: .jump), .init(at: foot), .init(at: top, move: .jump)],
        rest: restYaw)
    }
    return spots
  }

  /// DioramaScene.takeoff.
  private static func takeoff(
    onto top: SIMD3<Float>, near: Occupancy.Point, in layout: DecorLayout
  ) -> (at: SIMD3<Float>, depth: Double)? {
    let found = layout.takeoff(
      onto: (Double(top.x), Double(top.y), Double(top.z)), near: near, walkFrom: layout.spawnSpot(),
      floor: Double(floor), floorTop: Double(floorTop), scale: Double(catScale))
    return found.map { (floored($0.point), $0.depth) }
  }

  /// RoomController+Decor.cat(places:): down from her bed, to the floor beside the piece, then up onto a seat.
  private static func placed(_ layout: DecorLayout) -> [NookiSpot: CatWalker.Destination] {
    let spawn = layout.bedTakeoff()
    var spots: [NookiSpot: CatWalker.Destination] = [:]
    for plan in layout.catSpots() {
      var path: [CatWalker.Waypoint] = [
        .init(at: floored(spawn), move: .jump), .init(at: floored(plan.approach), move: .walk),
      ]
      var yaw = Float.pi * 0.75
      if let top = plan.top {
        path.append(.init(at: floored(top.point, floorTop + Float(top.height)), move: .jump))
        if let heading = plan.heading { yaw = Float(heading) }
      } else if let placement = layout.placement(of: plan.item) {
        let dx = DecorGrid.metres(placement.u) - plan.approach.x
        let dz = DecorGrid.metres(placement.v) - plan.approach.z
        yaw = Float(atan2(-dx, -dz))
      }
      let spot: NookiSpot =
        switch plan.use {
        case .sofa: .sofa
        case .windowSeat: .windowSeat
        case .post: .post
        case .catBed: .catBed
        case .crate: .crate
        }
      spots[spot] = CatWalker.Destination(
        id: "placed.\(plan.use.rawValue)", path: path, rest: yaw, bed: plan.top == nil ? nil : plan.item)
    }
    return spots
  }
}

/// RoomPieces.PieceFrame: a room piece's own points carried from where it comes to where the player stood it.
struct PieceFrame {
  let home: SIMD2<Float>
  let now: SIMD2<Float>
  let yaw: Float

  init?(_ id: String, in layout: DecorLayout) {
    guard let base = DecorItem.item(shopID: id)?.base, let placement = layout.placement(of: id) else { return nil }
    home = SIMD2(Float(DecorGrid.metres(base.u)), Float(DecorGrid.metres(base.v)))
    now = SIMD2(Float(DecorGrid.metres(placement.u)), Float(DecorGrid.metres(placement.v)))
    yaw = Float(placement.angle)
  }

  func map(_ point: SIMD3<Float>) -> SIMD3<Float> {
    let local = SIMD2(point.x, point.z) - home
    let c = cos(yaw), s = sin(yaw)
    let at = now + SIMD2(local.x * c + local.y * s, -local.x * s + local.y * c)
    return [at.x, point.y, at.y]
  }
}
