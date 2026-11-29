import Foundation

/// The games cabinet's lid as a place for the cat (`Tools/make_cabinet.py`): where she takes off from the floor,
/// where she lands on the lid, and which way she faces there.
public struct CabinetLid: Equatable, Sendable {
  /// On the floor, in metres.
  public let takeoff: Occupancy.Point
  /// Her origin on the lid: the floor's top plus the cabinet's height plus her paws' depth below it.
  public let top: CatHop.Point
  /// Radians about the up axis, as the scene turns her.
  public let yaw: Double

  public static func == (a: CabinetLid, b: CabinetLid) -> Bool {
    a.takeoff.x == b.takeoff.x && a.takeoff.z == b.takeoff.z && a.top.x == b.top.x
      && a.top.y == b.top.y && a.top.z == b.top.z && a.yaw == b.yaw
  }

  /// The piece in the catalog.
  public static let item = "base-nightstand"
  /// Where she lands from the piece's middle on the floor with no turn, metres: the lid's middle (the model is
  /// modelled at (-0.39, 0.33), its home cell's middle is (-0.40, 0.35)) moved 1.5 cm towards the cubbies, so
  /// landing nose first towards the wall she stays off it; every rest body still fits.
  static let landing = (dx: 0.025, dz: -0.02)
  /// Half the lid's size along x and z, metres.
  public static let half = (x: 0.105, z: 0.115)
  /// Metres from the room's floor top to her origin, as on the floor (her floor 0.023 over the top 0.014).
  static let paws = 0.009
  /// She faces along the lid's long side, towards the front of the room (+z): that way every rest body fits
  /// on it (`restBodies`); facing the camera, the loaf would hang 2 cm over each side.
  static let facing = Double.pi
  /// Each rest body's size on the floor at the room's cat scale, metres across her (x) and along her (z), from
  /// the splats' bounds (Mochi, MochiLoaf, MochiSleep; tail included).
  public static let restBodies: [(name: String, across: Double, along: Double)] = [
    ("sit", 0.106, 0.159), ("loaf", 0.191, 0.166), ("sleep", 0.132, 0.133),
  ]
  /// How far a rest body may reach past the lid's edge, metres: a paw or the tail's tip over it.
  public static let overhang = 0.01
  /// Where the floor stop for the lid is, from the piece's middle with no turn: in front of the cubbies.
  public static let stop = DecorFollow(piece: item, dx: 0.2, dz: -0.02)

  /// Which rest bodies fit on the lid facing `yaw` relative to the piece, standing where she lands, the
  /// overhang allowed.
  public static func bodiesThatFit(facing yaw: Double) -> [String] {
    let shift = landing.dx - 0.01
    return restBodies.filter { body in
      let c = abs(cos(yaw))
      let s = abs(sin(yaw))
      let x = body.across * c + body.along * s
      let z = body.across * s + body.along * c
      return x / 2 + shift <= half.x + overhang && z / 2 <= half.z + overhang
    }.map(\.name)
  }
}

extension DecorLayout {
  /// The way up onto the games cabinet's lid in `room`, nil when there is no room for her: no floor spot from
  /// which the jump up and back down keeps her whole body clear of everything else, or no room for her
  /// standing body on the lid itself.
  public func cabinetLid(
    floor: Double, floorTop: Double, scale: Double, in room: DecorRoom = .home
  ) -> CabinetLid? {
    guard let placement = placement(of: CabinetLid.item), placement.space == room.space,
      placement.surface == .floor, let item = DecorItem.item(shopID: CabinetLid.item),
      let near = visitStop("cabinet", in: room)
    else { return nil }
    let (dx, dz) = Self.turn(
      CabinetLid.landing.dx, CabinetLid.landing.dz, eighthTurns: placement.eighthTurns)
    let top: CatHop.Point = (
      DecorGrid.metres(placement.u) + dx, floorTop + item.height + CabinetLid.paws,
      DecorGrid.metres(placement.v) + dz
    )
    let yaw = CabinetLid.facing + placement.angle
    let others = solids(floorTop: floorTop, in: room, leaving: CabinetLid.item)
      .map { $0.grown(by: CatHop.clearance) }
    guard CatHop.depth(standingAt: top, yaw: yaw, among: others, scale: scale) == 0,
      let found = takeoff(
        onto: top, near: near, walkFrom: spawnSpot(in: room), floor: floor, floorTop: floorTop,
        scale: scale, in: room),
      found.depth == 0
    else { return nil }
    return CabinetLid(takeoff: found.point, top: top, yaw: yaw)
  }
}
