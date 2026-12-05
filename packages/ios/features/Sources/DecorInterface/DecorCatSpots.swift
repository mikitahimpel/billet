import Foundation

/// Where the cat can go to use a placed piece: a floor spot beside it she walks to, and for a seat the
/// top she climbs onto.
public struct CatSpotPlan: Equatable, Sendable {
  public let use: CatUse
  public let item: String
  /// On the floor, outside the piece and its margin, reachable from her bed.
  public let approach: Occupancy.Point
  /// Where she sits on a seat, with her origin's height above the floor's top in metres (`CatSeats.seat`); nil for
  /// a post, which she stands beside.
  public let top: (point: Occupancy.Point, height: Double)?
  /// Her heading on the seat (0 faces -z), facing its open side; nil where she faces the room's way.
  public let heading: Double?

  public static func == (a: CatSpotPlan, b: CatSpotPlan) -> Bool {
    a.use == b.use && a.item == b.item && a.approach.x == b.approach.x
      && a.approach.z == b.approach.z
      && a.top?.point.x == b.top?.point.x && a.top?.point.z == b.top?.point.z
      && a.top?.height == b.top?.height && a.heading == b.heading
  }
}

extension DecorLayout {
  /// One spot for each use the layout has a piece for, the first by name. A piece she cannot get to
  /// from her bed, with the others in the way, gives none, and so does one with no free cell beside it far enough
  /// off for her head: she would stand with her head in it before the jump.
  public func catSpots(in room: DecorRoom = .home) -> [CatSpotPlan] {
    let occupancy = occupancy(in: room)
    var plans: [CatSpotPlan] = []
    var seen = Set<CatUse>()
    for placement in placements.filter({ $0.space == room.space }).sorted(by: { $0.item < $1.item })
    {
      guard placement.surface == .floor, let item = DecorItem.item(shopID: placement.item),
        let use = item.cat, !seen.contains(use),
        let span = Self.span(of: placement, item: item),
        let approach = Self.approach(
          to: span, in: occupancy, from: room.spawn, gaps: [Self.headClear])
      else { continue }
      seen.insert(use)
      let spot = seatSpot(of: placement, item: item, span: span, in: room)
      let top: (Occupancy.Point, Double)? = CatSeats.seat(on: item).map { (spot.point, $0) }
      plans.append(
        CatSpotPlan(
          use: use, item: item.id, approach: approach, top: top,
          heading: top == nil ? nil : spot.heading))
    }
    return plans.sorted { $0.use.rawValue < $1.use.rawValue }
  }

  /// Where her seated body goes on a piece and her heading there (`CatSeats.spot`), about the middle of the piece
  /// as it is drawn, slid flush to a wall or a neighbour.
  func seatSpot(
    of placement: Placement, item: DecorItem, span: Span, in room: DecorRoom
  ) -> (point: Occupancy.Point, heading: Double?) {
    let flush = flushShift(of: placement, in: room)
    let middle = (x: span.x + flush.dx, z: span.z + flush.dz)
    return CatSeats.spot(on: item, at: placement, middle: middle)
  }

  /// How far off a piece she stands facing it with her head clear of it.
  static let headClear = Occupancy.noseReach + 0.01
  /// Nearer than her head's reach, for a piece she only has to get to: a hand's width off it.
  static let handsWidth = 0.07

  /// The free cell beside `span` she can walk to from `spawn`, with nothing else standing between it and the
  /// piece, the first of `gaps` off it that has one: by default far enough off that facing the piece her head is
  /// clear of it, else a hand's width off it. Square to a side's middle, then square to a side further along it,
  /// before off a corner, which is a long way to jump from; then nearest first.
  static func approach(
    to span: Span, in occupancy: Occupancy, from spawn: Occupancy.Point,
    gaps: [Double] = [headClear, handsWidth]
  ) -> Occupancy.Point? {
    for gap in gaps {
      // Counted in whole cells outward, so the grid never brings her nearer than the gap.
      let dx = (((span.halfX + gap) / DecorGrid.step) - 0.001).rounded(.up) * DecorGrid.step
      let dz = (((span.halfZ + gap) / DecorGrid.step) - 0.001).rounded(.up) * DecorGrid.step
      let sides: [Occupancy.Point] = [
        (span.x, span.z + dz), (span.x, span.z - dz), (span.x + dx, span.z), (span.x - dx, span.z),
      ]
      let corners: [Occupancy.Point] = [
        (span.x + dx, span.z + dz), (span.x - dx, span.z + dz), (span.x + dx, span.z - dz),
        (span.x - dx, span.z - dz),
      ]
      let along = Self.along(span, dx: dx, dz: dz)
      for around in [sides, along, corners] {
        let onGrid: [Occupancy.Point] = around.map {
          (DecorGrid.metres(DecorGrid.cell($0.x)), DecorGrid.metres(DecorGrid.cell($0.z)))
        }
        let open = onGrid.filter {
          !occupancy.isBlocked(at: $0) && occupancy.connects(from: spawn, to: [$0])
            && hypot($0.x - span.x, $0.z - span.z) <= longestJumpUp
            && !occupancy.crossesPiece(from: $0, to: span.nearest(to: $0), otherThan: span)
        }
        let spot = open.min {
          hypot($0.x - spawn.x, $0.z - spawn.z) < hypot($1.x - spawn.x, $1.z - spawn.z)
        }
        if let spot { return spot }
      }
    }
    return nil
  }

  /// Cells `dx` or `dz` off each side of `span`, slid along the side from its middle a cell at a time, as far as
  /// her shoulder still has the piece ahead of her: facing the piece from there she still faces it square.
  static func along(_ span: Span, dx: Double, dz: Double) -> [Occupancy.Point] {
    func offsets(_ half: Double) -> [Double] {
      let reach = Int(((half - Occupancy.shoulder) / DecorGrid.step).rounded(.down))
      guard reach >= 1 else { return [] }
      return (1...reach).flatMap { [Double($0) * DecorGrid.step, -Double($0) * DecorGrid.step] }
    }
    let acrossX: [Occupancy.Point] = offsets(span.halfX).flatMap {
      [(span.x + $0, span.z + dz), (span.x + $0, span.z - dz)]
    }
    let acrossZ: [Occupancy.Point] = offsets(span.halfZ).flatMap {
      [(span.x + dx, span.z + $0), (span.x - dx, span.z + $0)]
    }
    return acrossX + acrossZ
  }

  /// The longest way along the floor, in metres, between the middle of a piece she sits on and where she takes
  /// off for it or lands from it.
  static let longestJumpUp = 0.4
}
