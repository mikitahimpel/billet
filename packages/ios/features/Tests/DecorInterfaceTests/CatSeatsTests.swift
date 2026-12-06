import Foundation
import Testing

@testable import DecorInterface

/// She rests on what she sits on: every bed, sofa, seat and crate seats her on its measured surface, her origin the
/// floor's gap above it, never on its bounding box's top or a share of it; on a sofa or window seat at its measured
/// seat point, facing its open side, both turned with the piece.
@Suite struct CatSeatsTests {
  private var seats: [DecorItem] { DecorItem.all.filter { CatSeats.sitsOn($0) && !$0.isBase } }

  @Test func everyPieceSheSitsOnIsMeasured() {
    #expect(!seats.isEmpty)
    for item in seats {
      #expect(
        CatSeats.surface(of: item.id) != nil,
        "\(item.id) has no seat: measure it with tools/cat-motion/run.sh seats")
    }
  }

  @Test func everySurfaceLiesWithinItsPiece() {
    for item in seats {
      guard let surface = CatSeats.surface(of: item.id) else { continue }
      #expect(
        surface > 0 && surface <= item.height,
        "\(item.id): \(surface) m on a piece \(item.height) m tall")
    }
  }

  @Test func theTableHoldsOnlyPiecesSheSitsOn() {
    for id in CatSeats.surfaces.keys {
      let item = DecorItem.item(shopID: id)
      #expect(item.map(CatSeats.sitsOn) == true, "\(id) is not a piece she sits on")
    }
  }

  /// Wherever a piece stands, the top she jumps onto is its surface and her gap.
  @Test func herSpotOnEveryPieceIsItsSurface() throws {
    for item in seats {
      let surface = try #require(CatSeats.surface(of: item.id))
      let plan = firstPlan(for: item.id)
      let top = try #require(plan?.top, "\(item.id) gives no spot anywhere")
      #expect(abs(top.height - (surface + CatSeats.gap)) < 1e-9, "\(item.id)")
    }
  }

  /// With the room's own bed put away, she makes her home on a bought bed or sofa at its surface and her gap, at
  /// its seat point and heading; on one she would jump onto from behind, at its middle as before seat points.
  @Test func herHomeOnABoughtRestIsItsSurface() throws {
    for item in seats where item.isRest {
      let surface = try #require(CatSeats.surface(of: item.id))
      let placement = Placement(item: item.id, surface: .floor, u: -2, v: 6)
      let layout = DecorLayout(placements: [placement], stored: []).storing("base-donutbed")
      let home = try #require(layout.catHome(), "\(item.id) gives her no home")
      #expect(home.item == item.id)
      let span = try #require(DecorLayout.span(of: placement, item: item))
      let facing = CatSeats.point(of: item.id)?.heading
      let behind = facing.map {
        layout.isReachedFromBehind(span, facing: $0, in: layout.occupancy(), room: .home)
      }
      if behind == true {
        let middle = try #require(CatSeats.middleHome(on: item))
        #expect(abs(home.height - middle) < 1e-9, "\(item.id)")
        #expect(home.heading == nil, "\(item.id)")
      } else {
        #expect(abs(home.height - (surface + CatSeats.gap)) < 1e-9, "\(item.id)")
        #expect(home.heading == facing, "\(item.id)")
      }
    }
  }

  @Test func everySofaAndWindowSeatHasASeatPoint() {
    for item in seats where CatSeats.turns(item) {
      #expect(
        CatSeats.point(of: item.id) != nil,
        "\(item.id): measure it with tools/cat-motion/run.sh seats")
    }
    for id in CatSeats.points.keys {
      #expect(
        DecorItem.item(shopID: id).map(CatSeats.turns) == true, "\(id) has no use for a seat point")
    }
  }

  /// Her body, `bodyReach` round the point, stays over the piece, and she faces one of its four sides.
  @Test func everySeatPointLiesOnItsPieceFacingASide() throws {
    for (id, point) in CatSeats.points {
      let item = try #require(DecorItem.item(shopID: id))
      #expect(abs(point.x) + Self.bodyReach <= item.width / 2 + Self.overRim, "\(id)")
      #expect(abs(point.z) + Self.bodyReach <= item.depth / 2 + Self.overRim, "\(id)")
      let quarters = point.heading / (.pi / 2)
      #expect(abs(quarters - quarters.rounded()) < 1e-9, "\(id)")
    }
  }

  /// Turned a quarter, the round armchair's seat point and her heading turn with it, as the room turns its model:
  /// its open side faces +x unturned and -z a quarter turn on.
  @Test func theSeatPointTurnsWithThePiece() throws {
    let item = try #require(DecorItem.item(shopID: "armchair-round"))
    let point = try #require(CatSeats.point(of: "armchair-round"))
    let middle: Occupancy.Point = (0.4, -0.2)
    let unturned = CatSeats.spot(
      on: item, at: Placement(item: item.id, surface: .floor, u: 8, v: -4), middle: middle)
    #expect(abs(unturned.point.x - (middle.x + point.x)) < 1e-9)
    #expect(abs(unturned.point.z - (middle.z + point.z)) < 1e-9)
    #expect(unturned.heading == -.pi / 2)
    let quarter = CatSeats.spot(
      on: item, at: Placement(item: item.id, surface: .floor, u: 8, v: -4, eighthTurns: 2),
      middle: middle)
    #expect(abs(quarter.point.x - (middle.x + point.z)) < 1e-9)
    #expect(abs(quarter.point.z - (middle.z - point.x)) < 1e-9)
    #expect(abs((quarter.heading ?? 1) - 0) < 1e-9)
  }

  /// Beds and crates have no seat point: she sits in their middle and faces the room's way.
  @Test func aBedKeepsItsMiddle() throws {
    let item = try #require(DecorItem.item(shopID: "catbed"))
    let middle: Occupancy.Point = (0.1, 0.2)
    let spot = CatSeats.spot(
      on: item, at: Placement(item: item.id, surface: .floor, u: 2, v: 4, eighthTurns: 3),
      middle: middle)
    #expect(spot.point.x == middle.x && spot.point.z == middle.z && spot.heading == nil)
  }

  /// In the room's own bed she stands on the ring's inner slope and rests down on the dish, below the ring.
  @Test func inTheRoomsOwnBedSheRestsOnTheDish() {
    let floor = HomeCatAnchors.bedCenter.y
    let resting = HomeCatAnchors.bedSeat.y - HomeCatAnchors.bedNestle
    #expect(abs(resting - (floor + HomeCatAnchors.bedDish + Float(CatSeats.gap))) < 1e-6)
    #expect(HomeCatAnchors.bedNestle > 0)
    #expect(resting - floor < Self.donutRingTop)
  }

  /// Half her seated body's length in the room, as `seats` measures under it.
  private static let bodyReach = 0.0675
  /// How far her body's circle may reach past a piece's edge: `seats` lets a tenth of it hang over.
  private static let overRim = 0.02

  /// The donut bed's ring at its highest, above the floor's top (`tools/cat-motion/run.sh tops base-donutbed`).
  private static let donutRingTop: Float = 0.093

  private func firstPlan(for item: String) -> CatSpotPlan? {
    for u in stride(from: -Occupancy.reach, through: Occupancy.reach, by: 2) {
      for v in stride(from: -Occupancy.reach, through: Occupancy.reach, by: 2) {
        let layout = DecorLayout(
          placements: [Placement(item: item, surface: .floor, u: u, v: v)], stored: [])
        if let plan = layout.catSpots().first(where: { $0.item == item }) { return plan }
      }
    }
    return nil
  }
}
