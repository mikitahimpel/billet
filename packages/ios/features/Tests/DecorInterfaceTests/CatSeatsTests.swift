import Testing

@testable import DecorInterface

/// She rests on what she sits on: every bed, sofa, seat and crate seats her on its measured surface, her origin the
/// floor's gap above it, never on its bounding box's top or a share of it.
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

  /// Wherever a piece stands, the top she jumps onto is its surface plus her gap.
  @Test func herSpotOnEveryPieceIsItsSurface() throws {
    for item in seats {
      let surface = try #require(CatSeats.surface(of: item.id))
      let plan = firstPlan(for: item.id)
      let top = try #require(plan?.top, "\(item.id) gives no spot anywhere")
      #expect(abs(top.height - (surface + CatSeats.gap)) < 1e-9, "\(item.id)")
    }
  }

  /// With the room's own bed put away, she makes her home on a bought bed or sofa at its surface plus her gap.
  @Test func herHomeOnABoughtRestIsItsSurface() throws {
    for item in seats where item.isRest {
      let surface = try #require(CatSeats.surface(of: item.id))
      let layout = DecorLayout(
        placements: [Placement(item: item.id, surface: .floor, u: -2, v: 6)], stored: []
      )
      .storing("base-donutbed")
      let home = try #require(layout.catHome(), "\(item.id) gives her no home")
      #expect(home.item == item.id)
      #expect(abs(home.height - (surface + CatSeats.gap)) < 1e-9, "\(item.id)")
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
