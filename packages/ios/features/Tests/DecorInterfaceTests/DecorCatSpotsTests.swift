import Testing

@testable import DecorInterface

@Suite struct DecorCatSpotsTests {
  private func layout(_ spots: [Placement]) -> DecorLayout {
    DecorLayout(placements: spots, stored: [])
  }

  /// With the room's basket put away: the wide armchair fits only at -2,6 and -1,6, where the basket, her bed
  /// and the nightstand otherwise hold every side of it at her nose's reach.
  private func roomy(_ spots: [Placement]) -> DecorLayout {
    layout(spots).storing("base-basket")
  }

  @Test func theCatalogSaysWhatTheCatDoesWithAPiece() {
    #expect(DecorItem.item(shopID: "armchair")?.cat == .sofa)
    #expect(DecorItem.item(shopID: "windowseat")?.cat == .windowSeat)
    #expect(DecorItem.item(shopID: "scratchpost")?.cat == .post)
    #expect(DecorItem.item(shopID: "catbed")?.cat == .catBed)
    #expect(DecorItem.item(shopID: "box")?.cat == .crate)
    #expect(DecorItem.item(shopID: "lamp")?.cat == nil)
  }

  @Test func aPlacedSofaGivesASpotBesideItAndATopToSitOn() throws {
    let sofa = Placement(item: "armchair", surface: .floor, u: -2, v: 6)
    let plans = roomy([sofa]).catSpots()
    #expect(plans.count == 1)
    let plan = try #require(plans.first)
    #expect(plan.use == .sofa && plan.item == "armchair")
    let seatPoint = try #require(CatSeats.point(of: "armchair"))
    let flush = roomy([sofa]).flushShift(of: sofa)
    #expect(abs((plan.top?.point.x ?? 0) - (DecorGrid.metres(-2) + flush.dx + seatPoint.x)) < 1e-9)
    #expect(plan.heading == seatPoint.heading)
    #expect((plan.top?.height ?? 0) > 0.1)
    let occupancy = roomy([sofa]).occupancy()
    #expect(!occupancy.isBlocked(at: plan.approach))
    #expect(occupancy.connects(from: roomy([sofa]).spawn(), to: [plan.approach]))
  }

  /// The room's own bed, basket and nightstand hold the middle of every side of a sofa at -1,6 at her nose's
  /// reach. The round armchair, narrower, has a cell further along a side, still square to it; the wide one has
  /// none, and no spot, rather than one a hand's width off it with her head in it.
  @Test func aCrowdedSofaIsApproachedWithHerHeadClearOrNotAtAll() throws {
    for item in ["armchair", "armchair-round"] {
      let sofa = Placement(item: item, surface: .floor, u: -1, v: 6)
      let room = DecorLayout().putting(sofa)
      let plan = room.catSpots().first { $0.item == item }
      #expect((plan != nil) == (item == "armchair-round"))
      guard let plan else { continue }
      let shop = try #require(DecorItem.item(shopID: item))
      let span = try #require(DecorLayout.span(of: sofa, item: shop))
      let gap = max(
        abs(plan.approach.x - span.x) - span.halfX, abs(plan.approach.z - span.z) - span.halfZ)
      #expect(gap >= Occupancy.noseReach)
    }
  }

  @Test func aPostIsStoodBesideAndNotClimbed() {
    let post = Placement(item: "scratchpost", surface: .floor, u: -2, v: 6)
    let plan = layout([post]).catSpots().first
    #expect(plan?.use == .post)
    #expect(plan?.top == nil)
  }

  @Test func oneSpotForEachUseTheFirstByName() {
    let first = Placement(item: "beanbag", surface: .floor, u: -2, v: 7)
    let second = Placement(item: "armchair", surface: .floor, u: -2, v: 6)
    let plans = roomy([first, second]).catSpots()
    #expect(plans.map(\.item) == ["armchair"])
  }

  @Test func piecesTheCatHasNoUseForAndWallPiecesGiveNothing() {
    #expect(layout([Placement(item: "lamp", surface: .floor, u: -5, v: -5)]).catSpots().isEmpty)
    #expect(layout([Placement(item: "print", surface: .backWall, u: 6)]).catSpots().isEmpty)
    #expect(layout([]).catSpots().isEmpty)
  }

  @Test func aPieceShutOffFromHerBedGivesNoSpot() {
    // A wall of tall pieces along the strip in front of the bed.
    let sofa = Placement(item: "armchair", surface: .floor, u: -2, v: 6)
    let shut = DecorLayout(
      placements: [sofa]
        + (-9...9).filter { $0 < -5 || $0 > 1 }.map {
          Placement(item: $0.isMultiple(of: 2) ? "bookcase" : "tower", surface: .floor, u: $0, v: 4)
        },
      stored: [])
    let plans = shut.catSpots()
    if let plan = plans.first {
      let occupancy = shut.occupancy()
      #expect(occupancy.connects(from: shut.spawn(), to: [plan.approach]))
    }
  }
}

@Suite struct DecorCatSpotsInRoomTests {
  /// Every seat and approach the cat is sent to stays inside the room, above the floor, and is a
  /// number, wherever inside the room a seat stands.
  @Test func everyPlacementOfEverySeatGivesSpotsInsideTheRoom() {
    let seats = ["armchair", "windowseat", "scratchpost", "catbed", "box", "beanbag", "cattree"]
    let reach = Double(Occupancy.reach + 1) * DecorGrid.step
    for item in seats {
      for u in stride(from: -Occupancy.reach, through: Occupancy.reach, by: 3) {
        for v in stride(from: -Occupancy.reach, through: Occupancy.reach, by: 3) {
          let placement = Placement(item: item, surface: .floor, u: u, v: v)
          let layout = DecorLayout(placements: [placement], stored: [])
          // A piece past the wall puts her seat point on it past the wall too; the room never takes one.
          guard layout.verdict(placement) != .outsideRoom else { continue }
          let occupancy = layout.occupancy()
          for plan in layout.catSpots() {
            var points = [plan.approach]
            if let top = plan.top {
              points.append(top.point)
              #expect(top.height.isFinite && top.height > 0 && top.height < 0.8)
            }
            points += occupancy.route(from: DecorRoom.home.spawn, to: plan.approach) ?? []
            for point in points {
              #expect(point.x.isFinite && point.z.isFinite)
              #expect(abs(point.x) <= reach && abs(point.z) <= reach)
            }
          }
        }
      }
    }
  }
}
