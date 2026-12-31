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
        let span = Self.span(of: placement, item: item)
      else { continue }
      let spot = seatSpot(of: placement, item: item, span: span, in: room)
      guard
        let seatApproach = Self.approach(
          to: span, in: occupancy, from: room.spawn, gaps: [Self.headClear], facing: spot.heading)
      else { continue }
      let approach: Occupancy.Point
      let top: (Occupancy.Point, Double)?
      let heading: Double?
      if let facing = spot.heading, Self.isBehind(seatApproach, of: span, facing: facing) {
        guard
          let middleApproach = Self.approach(
            to: span, in: occupancy, from: room.spawn, gaps: [Self.headClear])
        else { continue }
        approach = middleApproach
        top = CatSeats.middleSeat(on: item).map { ((span.x, span.z), $0) }
        heading = nil
      } else {
        approach = seatApproach
        top = CatSeats.seat(on: item).map { (spot.point, $0) }
        heading =
          spot.heading.map {
            Self.heading($0, at: spot.point, on: span, in: occupancy, from: seatApproach)
          } ?? Self.openHeading(at: spot.point, on: span, in: occupancy)
      }
      seen.insert(use)
      plans.append(
        CatSpotPlan(
          use: use, item: item.id, approach: approach, top: top,
          heading: top == nil ? nil : heading))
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

  /// Whether the cell she jumps up from stands behind a seat whose open side faces `facing`: then
  /// she keeps the middle of the piece (`CatSeats.middleSeat`), as onto the seat point she would
  /// jump through its back.
  static func isBehind(_ approach: Occupancy.Point, of span: Span, facing: Double) -> Bool {
    isAhead(approach, of: span, facing: facing + .pi)
  }

  /// Whether a seat whose open side faces `facing` is reached only from behind.
  func isReachedFromBehind(
    _ span: Span, facing: Double, in occupancy: Occupancy, room: DecorRoom
  ) -> Bool {
    let approach = Self.approach(
      to: span, in: occupancy, from: room.spawn, gaps: [Self.headClear], facing: facing)
    return approach.map { Self.isBehind($0, of: span, facing: facing) } ?? false
  }

  /// How far ahead of her origin her head reaches lying on a seat: on a beanbag turned to face the
  /// nightstand, lying down she reached 0.16 to 0.19 m ahead (`tools/cat-motion/run.sh sweep`).
  static let lyingReach = 0.2

  /// Her heading at `seat` on a seat whose open side faces `facing`: that, unless lying down there
  /// would put her head in a wall or another piece. Then a quarter turn, toward the side she jumped
  /// up from first, so she lies along the open side; never toward the back.
  static func heading(
    _ facing: Double, at seat: Occupancy.Point, on span: Span, in occupancy: Occupancy,
    from approach: Occupancy.Point
  ) -> Double {
    let quarter = Double.pi / 2
    let toApproach = atan2(-(approach.x - span.x), -(approach.z - span.z))
    let towardApproach = remainder(toApproach - facing, 2 * .pi) > 0 ? quarter : -quarter
    let headings = [facing, facing + towardApproach, facing - towardApproach]
    return headings.first { !isShut(ahead: $0, of: seat, on: span, in: occupancy) } ?? facing
  }

  /// Her heading on a round seat with no open side (a cat bed): nil, the room's way as RoomController
  /// gives such a seat (`roomFacing`), unless a wall or another piece stands within her lying reach
  /// ahead; then the nearest eighth turn from it that is clear. Turned to the nightstand from a cat
  /// bed beside it, her crouch and pounce went 32 mm into it.
  static func openHeading(
    at seat: Occupancy.Point, on span: Span, in occupancy: Occupancy
  ) -> Double? {
    guard isShut(ahead: roomFacing, of: seat, on: span, in: occupancy) else { return nil }
    let eighth = Double.pi / 4
    for step in 1...4 {
      for side in [1.0, -1.0] {
        let heading = roomFacing + side * Double(step) * eighth
        if !isShut(ahead: heading, of: seat, on: span, in: occupancy) { return heading }
      }
    }
    return nil
  }

  /// The way she faces on a seat with no heading of its own (RoomController's `cat(places:)`).
  public static let roomFacing = 0.75 * Double.pi

  /// Whether a wall or a piece other than her seat stands within `lyingReach` ahead of `seat`. The
  /// room is walled on its -x and -z sides only.
  static func isShut(
    ahead heading: Double, of seat: Occupancy.Point, on span: Span, in occupancy: Occupancy
  ) -> Bool {
    let head = (x: seat.x - sin(heading) * lyingReach, z: seat.z - cos(heading) * lyingReach)
    let isWalled = head.x < -Occupancy.wall || head.z < -Occupancy.wall
    return isWalled || occupancy.crossesPiece(from: seat, to: head, otherThan: span)
  }

  /// Whether `point` stands beyond the side of `span` that heading `facing` looks out of. Heading 0
  /// faces -z, as the walker's does.
  static func isAhead(_ point: Occupancy.Point, of span: Span, facing: Double) -> Bool {
    let ahead = (x: -sin(facing), z: -cos(facing))
    let along = (point.x - span.x) * ahead.x + (point.z - span.z) * ahead.z
    let edge = abs(ahead.x) * span.halfX + abs(ahead.z) * span.halfZ
    return along > edge
  }

  /// How far off a piece she stands facing it with her head clear of it.
  static let headClear = Occupancy.noseReach + 0.01
  /// Nearer than her head's reach, for a piece she only has to get to: a hand's width off it.
  static let handsWidth = 0.07

  /// The free cell beside `span` she can walk to from `spawn`, with nothing else standing between it and the
  /// piece, the first of `gaps` off it that has one: by default far enough off that facing the piece her head is
  /// clear of it, else a hand's width off it. Square to a side's middle, then square to a side further along it,
  /// before off a corner, which is a long way to jump from; then nearest first. On a seat whose open
  /// side faces `facing`, from in front of that side first, so she never jumps up over its back.
  static func approach(
    to span: Span, in occupancy: Occupancy, from spawn: Occupancy.Point,
    gaps: [Double] = [headClear, handsWidth], facing: Double? = nil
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
      var groups = [sides, along, corners]
      if let facing {
        let ahead = (sides + along).filter { isAhead($0, of: span, facing: facing) }
        groups.insert(ahead, at: 0)
      }
      for around in groups {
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
