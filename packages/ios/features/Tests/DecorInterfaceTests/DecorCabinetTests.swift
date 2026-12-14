import Foundation
import Testing

@testable import DecorInterface

@Suite struct DecorCabinetTests {
  /// DioramaScene's: her floor, the floor's top and her scale.
  private let floor = 0.023
  private let floorTop = 0.014
  private let scale = 0.68

  private func lid(in layout: DecorLayout) -> CabinetLid? {
    layout.cabinetLid(floor: floor, floorTop: floorTop, scale: scale)
  }

  @Test func inTheRoomAsItComesSheGoesUpFromTheFloorBeforeTheCubbies() throws {
    let room = DecorLayout()
    let way = try #require(lid(in: room))
    // By the lid's middle, Tools/make_cabinet.py's (-0.39, 0.33), at the cabinet's height over the floor's top.
    #expect(abs(way.top.x - -0.375) < 1e-9)
    #expect(abs(way.top.z - 0.33) < 1e-9)
    #expect(abs(way.top.y - (floorTop + 0.203 + 0.009)) < 1e-9)
    // In front of the cubbies, out of the cabinet's footprint, and no further than she jumps up.
    #expect(way.takeoff.x > -0.39 + CabinetLid.half.x)
    #expect(hypot(way.takeoff.x - way.top.x, way.takeoff.z - way.top.z) <= CatHop.longestUp)
    #expect(room.occupancy().route(from: room.spawnSpot(), to: way.takeoff) != nil)
    let solids = room.solids(floorTop: floorTop).map { $0.grown(by: CatHop.clearance) }
    let from = (way.takeoff.x, floor, way.takeoff.z)
    #expect(CatHop.depth(from: from, to: way.top, among: solids, scale: scale) == 0)
    #expect(CatHop.depth(from: way.top, to: from, among: solids, scale: scale) == 0)
  }

  @Test func landingNoseFirstTowardsTheWallSheStaysOffIt() throws {
    let way = try #require(lid(in: DecorLayout()))
    let landing = try #require(
      CatHop.sweep(from: (way.takeoff.x, floor, way.takeoff.z), to: way.top, scale: scale).last)
    // The left wall's inside is at x -0.5.
    #expect(landing.allSatisfy { $0.x > -0.5 })
  }

  @Test func sheFacesAlongTheLidWhereEveryRestBodyFits() {
    #expect(CabinetLid.bodiesThatFit(facing: CabinetLid.facing) == ["sit", "loaf", "sleep"])
    #expect(CabinetLid.bodiesThatFit(facing: .pi / 2) == ["sit", "loaf", "sleep"])
    // Facing the camera, as she does on the window seat, the loaf hangs over the sides.
    #expect(!CabinetLid.bodiesThatFit(facing: 0.75 + .pi).contains("loaf"))
  }

  @Test func turnedAQuarterSheStillFacesAlongItsLongSide() throws {
    // At the front of the room, its cubbies facing the window seat.
    let room = DecorLayout().putting(
      Placement(item: CabinetLid.item, surface: .floor, u: -1, v: 8, quarterTurns: 1))
    let way = try #require(lid(in: room))
    #expect(abs(way.yaw - (CabinetLid.facing + .pi / 2)) < 1e-9)
  }

  @Test func withAPieceStandingBeforeTheCubbiesSheDoesNotGoUp() {
    let blocked = DecorLayout().putting(
      Placement(item: "armchair", surface: .floor, u: -4, v: 7, quarterTurns: 1))
    #expect(lid(in: blocked) == nil)
  }
}
