import Testing

@testable import DecorInterface

/// She rests on what she sits on: every bed, sofa, seat and crate seats her on its measured surface, her origin the
/// floor's gap above it, never on its bounding box's top or a share of it. Only a soft seat lifts her by
/// `CatSeats.softRise`, so she sinks part way into it.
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

  /// Wherever a piece stands, the top she jumps onto is its surface, its rise and her gap; an armchair's is still
  /// 0.9 of its height.
  @Test func herSpotOnEveryPieceIsItsSurface() throws {
    for item in seats {
      let surface = try #require(CatSeats.surface(of: item.id))
      let plan = firstPlan(for: item.id)
      let top = try #require(plan?.top, "\(item.id) gives no spot anywhere")
      let rest = surface + CatSeats.rise(on: item.id) + CatSeats.gap
      let expected = CatSeats.legacy.contains(item.id) ? item.height * 0.9 : rest
      #expect(abs(top.height - expected) < 1e-9, "\(item.id)")
    }
  }

  /// With the room's own bed put away, she makes her home on a bought bed or sofa at its surface, rise and gap; on
  /// an armchair still 0.9 of its height and 5 cm more.
  @Test func herHomeOnABoughtRestIsItsSurface() throws {
    for item in seats where item.isRest {
      let surface = try #require(CatSeats.surface(of: item.id))
      let layout = DecorLayout(
        placements: [Placement(item: item.id, surface: .floor, u: -2, v: 6)], stored: []
      )
      .storing("base-donutbed")
      let home = try #require(layout.catHome(), "\(item.id) gives her no home")
      #expect(home.item == item.id)
      let rest = surface + CatSeats.rise(on: item.id) + CatSeats.gap
      let expected = CatSeats.legacy.contains(item.id) ? item.height * 0.9 + 0.05 : rest
      #expect(abs(home.height - expected) < 1e-9, "\(item.id)")
    }
  }

  /// Only the armchairs, both of them, keep the old seat, until their seat point and heading are measured.
  @Test func onlyTheArmchairsKeepTheOldSeat() {
    #expect(CatSeats.legacy == ["armchair", "armchair-round"])
    for id in CatSeats.legacy {
      #expect(DecorItem.item(shopID: id)?.cat == .sofa, "\(id)")
    }
  }

  /// Only the beanbags give, by no more than their dish rises, and she still rests below their top.
  @Test func onlyTheBeanbagsGive() {
    #expect(CatSeats.soft == ["beanbag", "beanbag-sage", "beanbag-terracotta"])
    #expect(CatSeats.softRise > 0 && CatSeats.softRise < Self.beanbagDishRise)
    for item in seats {
      let rise = CatSeats.rise(on: item.id)
      #expect(rise == (CatSeats.soft.contains(item.id) ? CatSeats.softRise : 0), "\(item.id)")
      guard let seat = CatSeats.seat(on: item), !CatSeats.legacy.contains(item.id) else { continue }
      #expect(seat - CatSeats.gap < item.height, "\(item.id) seats her above its top")
    }
  }

  /// In the room's own bed she stands on the ring's inner slope and rests down on the dish, below the ring.
  @Test func inTheRoomsOwnBedSheRestsOnTheDish() {
    let floor = HomeCatAnchors.bedCenter.y
    let resting = HomeCatAnchors.bedSeat.y - HomeCatAnchors.bedNestle
    #expect(abs(resting - (floor + HomeCatAnchors.bedDish + Float(CatSeats.gap))) < 1e-6)
    #expect(HomeCatAnchors.bedNestle > 0)
    #expect(resting - floor < Self.donutRingTop)
  }

  /// How far a beanbag's top rises from its middle to its edge under her body, the least of the three
  /// (`tools/cat-motion/run.sh seats`: body p50 against max).
  private static let beanbagDishRise = 0.076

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
