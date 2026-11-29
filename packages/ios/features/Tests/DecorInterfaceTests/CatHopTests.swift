import Foundation
import Testing

@testable import DecorInterface

/// Her whole body through a jump against what stands in the Home room, with the numbers the room
/// uses (DioramaScene): her origin 0.023 up on the floor, the floor's top at 0.014, drawn at 0.68.
struct CatHopTests {
  private let floor = 0.023
  private let floorTop = 0.014
  private let scale = 0.68

  private func seatTop(at v: Int) -> CatHop.Point { (-0.38, 0.295, DecorGrid.metres(v) + 0.01) }

  private func layout(seatAt v: Int) -> DecorLayout {
    DecorLayout().putting(Placement(item: "base-windowseat", surface: .floor, u: -8, v: v))
  }

  private func depthBothWays(_ stop: Occupancy.Point, _ top: CatHop.Point, in layout: DecorLayout)
    -> Double
  {
    let solids = layout.solids(floorTop: floorTop)
    let from = (stop.x, floor, stop.z)
    return max(
      CatHop.depth(from: from, to: top, among: solids, scale: scale),
      CatHop.depth(from: top, to: from, among: solids, scale: scale))
  }

  @Test func fromTheWindowSeatsOwnStopSheGoesThroughItsBoard() throws {
    let room = DecorLayout()
    let stop = try #require(room.visitStop("sill"))
    let solids = room.solids(floorTop: floorTop)
    let from = (stop.x, floor, stop.z)
    #expect(CatHop.depth(from: from, to: seatTop(at: 0), among: solids, scale: scale) > 0.03)
  }

  @Test(arguments: [0, 2, 4, 6])
  func theStopTheRoomPicksForTheWindowSeatIsClearUpAndDown(v: Int) throws {
    let room = layout(seatAt: v)
    let near = try #require(room.visitStop("sill"))
    let takeoff = try #require(
      room.takeoff(
        onto: seatTop(at: v), near: near, walkFrom: room.spawnSpot(), floor: floor,
        floorTop: floorTop, scale: scale))
    #expect(takeoff.depth == 0)
    #expect(depthBothWays(takeoff.point, seatTop(at: v), in: room) == 0)
    #expect(!room.occupancy().isBlocked(at: takeoff.point))
    #expect(room.occupancy().route(from: room.spawnSpot(), to: takeoff.point) != nil)
  }

  /// Pushed back into the corner, the seat leaves only a strip beside it, too near to jump from
  /// clear: the room then leaves the seat out of her visits.
  @Test func withTheSeatPushedBackNoStopIsClear() throws {
    let room = layout(seatAt: -4)
    let near = try #require(room.visitStop("sill"))
    let takeoff = room.takeoff(
      onto: seatTop(at: -4), near: near, walkFrom: room.spawnSpot(), floor: floor,
      floorTop: floorTop, scale: scale)
    #expect(takeoff.map { $0.depth > 0 } ?? true)
  }

  @Test func upTheTreeFromItsFootSheClipsThePlatformAndFromTheRoomsStopSheDoesNot() throws {
    let room = DecorLayout()
    let tree = try #require(room.placement(of: "base-cattree"))
    let foot = try #require(room.anchors().first)
    let top = (DecorGrid.metres(tree.u), 0.396, DecorGrid.metres(tree.v))
    #expect(depthBothWays(foot, top, in: room) > 0)
    let takeoff = try #require(
      room.takeoff(
        onto: top, near: foot, walkFrom: room.spawnSpot(), floor: floor, floorTop: floorTop,
        scale: scale))
    #expect(takeoff.depth == 0)
    #expect(depthBothWays(takeoff.point, top, in: room) == 0)
  }

  @Test func withNothingStandingAPounceAndAJumpDownAreClear() {
    let solids: [CatHop.Solid] = []
    let pounce = CatHop.depth(
      from: (0, floor, 0.3), to: (0.25, floor, 0.3), among: solids, scale: scale)
    #expect(pounce == 0)
    let down = CatHop.depth(
      from: (0.36, 0.396, -0.36), to: (0.36, floor, -0.02), among: solids, scale: scale)
    #expect(down == 0)
  }

  /// Down from a ledge she leaves it level and drops later, as `CatWalker.jump` flies a descent.
  @Test func downFromALedgeSheDropsLate() {
    let poses = CatHop.poses(from: (0, 0.3, 0), to: (0.3, 0, 0))
    let quarter = poses[1 + CatHop.samples / 4].at
    #expect(quarter.y > 0.28)
  }

  private struct Lcg: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return state
    }
  }

  /// Rooms rearranged at random: wherever the tree stands she has a clear way up and down it, and
  /// the ball pounce from beside her bed, when the room allows one, goes through nothing.
  @Test(.timeLimit(.minutes(3)))
  func inARoomRearrangedAtRandomTheTreeAndTheBallAreClear() {
    var random = Lcg(state: 7)
    let pieces = DecorItem.all.filter {
      $0.mount == .floor && !$0.isFlat && ($0.base?.space ?? .living) == .living
    }.map(\.id)
    var trees = 0
    var pounces = 0
    var faults: [String] = []
    // Two dozen rooms keep it well inside its time limit in a debug build.
    for _ in 0..<24 {
      var room = DecorLayout()
      var moves: [String] = []
      for _ in 0..<Int.random(in: 1...5, using: &random) {
        guard let item = pieces.randomElement(using: &random) else { continue }
        let placement = Placement(
          item: item, surface: .floor, u: Int.random(in: -9...9, using: &random),
          v: Int.random(in: -9...9, using: &random),
          eighthTurns: Int.random(in: 0..<8, using: &random))
        guard room.verdict(placement) == .fits else { continue }
        room = room.putting(placement)
        moves.append("\(item) at \(placement.u), \(placement.v)")
      }
      if let tree = room.placement(of: "base-cattree"), let foot = room.anchors().first {
        trees += 1
        let top = (DecorGrid.metres(tree.u), 0.396, DecorGrid.metres(tree.v))
        let takeoff = room.takeoff(
          onto: top, near: foot, walkFrom: room.spawnSpot(), floor: floor, floorTop: floorTop,
          scale: scale)
        if takeoff?.depth != 0 { faults.append("tree: \(moves)") }
      }
      let spawn = room.spawnSpot()
      if let ball = room.visitStop("ball"), room.canHop(from: spawn, to: ball) {
        pounces += 1
        let depth = CatHop.depth(
          from: (spawn.x, floor, spawn.z), to: (ball.x, floor, ball.z),
          among: room.solids(floorTop: floorTop), scale: scale)
        if depth > 0 { faults.append("pounce \(Int(depth * 1000)) mm: \(moves)") }
      }
    }
    #expect(faults == [])
    #expect(trees > 12)
    #expect(pounces > 12)
  }
}
