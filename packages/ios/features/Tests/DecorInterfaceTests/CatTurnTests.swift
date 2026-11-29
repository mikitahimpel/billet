import Foundation
import Testing

@testable import DecorInterface

/// No part of her passes through a piece as she comes round to set off, and a hair's difference in
/// the way she faces never swaps the side she turns to.
@Suite struct CatTurnTests {
  private struct Lcg: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return state
    }
  }

  /// What the Home room draws her at.
  private static let body = CatTurn.outline(scale: 0.68)
  /// Her usual pace and a game's eager one (CatPace).
  private static let usual = CatTurn.Pace(walkSpeed: 0.14, rampTime: 0.6, turnRate: 2.5)
  private static let eager = CatTurn.Pace(walkSpeed: 0.2, rampTime: 0.4, turnRate: 4.5)
  private static let brush = CatTurn.brush
  /// The most a turn may brush a piece where she stands too tight to turn clear: half of what a
  /// slot a little narrower than she is long forces on a full turn.
  private static let slot = 0.015

  private func facing(_ dx: Double, _ dz: Double) -> Double { atan2(-dx, -dz) }

  /// The poses the turn takes her through to `target`.
  private func poses(
    of turn: CatTurn, at: Occupancy.Point, yaw: Double, to target: Occupancy.Point,
    pace: CatTurn.Pace = usual
  ) -> [CatTurn.Pose] {
    switch turn.way {
    case .asSheWalks:
      CatTurn.walkingPoses(at: at, yaw: yaw, sweep: turn.sweep, to: target, pace: pace)
    case .onTheSpot(let shift):
      CatTurn.spotPoses(at: at, yaw: yaw, sweep: turn.sweep, shift: shift, to: target)
    }
  }

  /// How deep the walk alone, the shortest way round as she goes, takes her.
  private func walkAlone(
    in occupancy: Occupancy, at: Occupancy.Point, yaw: Double, to target: Occupancy.Point
  ) -> Double {
    let sweep = CatTurn.shortest(from: yaw, to: CatTurn.facing(from: at, to: target))
    let poses = CatTurn.walkingPoses(at: at, yaw: yaw, sweep: sweep, to: target, pace: Self.usual)
    return occupancy.depth(along: poses, Self.body)
  }

  /// Every floor stop she walks between.
  private func stops(_ layout: DecorLayout) -> [Occupancy.Point] {
    var stops = [layout.spawnSpot()]
    for name in DecorRoom.home.visitFollows.keys.sorted() where layout.canVisit(name) {
      if let stop = layout.visitStop(name) { stops.append(stop) }
    }
    stops += layout.anchors()
    stops += layout.catSpots().map(\.approach)
    return stops
  }

  /// The post on the open floor before the window seat, she beyond it seated facing the window, and
  /// sent back round it (the harness's post-in-the-way): the way out is about straight behind her.
  /// She stands in a slot between the post and the nightstand narrower than she is long, so no way
  /// round is wholly clear; the walk alone swung her nose into the post on one side of straight
  /// behind.
  @Test func beyondThePostWithTheWayBackBehindHerSheTurnsAwayFromIt() throws {
    let layout = DecorLayout().putting(Placement(item: "scratchpost", surface: .floor, u: -1, v: 7))
    let occupancy = layout.occupancy()
    let start = try #require(occupancy.nearestFree(to: (0.15, 0.3)))
    let far = try #require(occupancy.nearestFree(to: (-0.22, 0.38)))
    let corners = try #require(occupancy.route(from: far, to: start))
    let first = corners.first ?? start
    let toPost = 0.05

    var sides = Set<Bool>()
    var deepestAlone = 0.0
    for hair in stride(from: -0.1, through: 0.1, by: 0.01) {
      let yaw = facing(0, 1) + hair
      deepestAlone = max(deepestAlone, walkAlone(in: occupancy, at: far, yaw: yaw, to: first))
      let turn = occupancy.turn(
        at: far, from: yaw, toward: first, outline: Self.body, pace: Self.usual)
      let way = poses(of: turn, at: far, yaw: yaw, to: first)
      #expect(turn.depth < Self.slot, "a hair of \(hair)")
      #expect(occupancy.depth(along: way, Self.body) == turn.depth, "a hair of \(hair)")
      sides.insert(turn.sweep > 0)
    }
    #expect(deepestAlone > toPost)
    #expect(sides == [false])
  }

  /// Facing a post a few centimetres off her nose, a little to her right, with the way on straight
  /// behind: both sides are clear, and a hair either side of straight behind she turns to her left,
  /// her nose swinging away from it.
  @Test func beforeAPostAHairEitherWayGivesTheSameSide() {
    let occupancy = Occupancy(spans: [Span(x: 0.03, z: -0.2, halfX: 0.06, halfZ: 0.06)])
    let behind: Occupancy.Point = (0, 0.3)
    var sides = Set<Bool>()
    for hair in stride(from: -0.05, through: 0.05, by: 0.01) {
      let turn = occupancy.turn(
        at: (0, 0), from: hair, toward: behind, outline: Self.body, pace: Self.usual)
      #expect(turn.depth == 0)
      #expect(turn.way == .asSheWalks)
      sides.insert(turn.sweep > 0)
    }
    #expect(sides == [true])
  }

  @Test func onOpenFloorSheTurnsTheShortestWayAsSheWalks() {
    let occupancy = Occupancy(spans: [])
    for target in stride(from: -2.7, through: 2.7, by: 0.3) {
      let yaw = 0.2
      let heading = yaw + target
      let point = (-sin(heading) * 0.3, -cos(heading) * 0.3)
      let turn = occupancy.turn(
        at: (0, 0), from: yaw, toward: point, outline: Self.body, pace: Self.usual)
      #expect(turn.way == .asSheWalks)
      #expect(abs(turn.sweep - target) < 1e-9)
    }
  }

  /// In the room as it comes, every walk she sets off on from a stop she walked to, facing the way
  /// she came in: a turn changes only where the walk alone went into a piece or the way on is
  /// nearly straight behind.
  @Test func aClearTurnInTheRoomAsItComesIsTheWalksOwn() {
    let layout = DecorLayout()
    let occupancy = layout.occupancy()
    let stops = stops(layout)
    var kept = 0
    var changed = 0
    for before in stops {
      for from in stops where from != before {
        guard let into = occupancy.route(from: before, to: from) else { continue }
        let yaw = CatTurn.facing(from: into.last ?? before, to: from)
        for to in stops where to != from && to != before {
          let first = occupancy.route(from: from, to: to)?.first ?? to
          let shortest = CatTurn.shortest(from: yaw, to: CatTurn.facing(from: from, to: first))
          let turn = occupancy.turn(
            at: from, from: yaw, toward: first, outline: Self.body, pace: Self.usual)
          if turn == CatTurn(sweep: shortest, way: .asSheWalks, depth: 0) {
            kept += 1
            continue
          }
          changed += 1
          let nearlyBehind = abs(shortest) >= .pi - CatTurn.nearlyBehind
          let alone = walkAlone(in: occupancy, at: from, yaw: yaw, to: first)
          #expect(nearlyBehind || alone > 0, "at \(from) from \(yaw) to \(first): \(turn)")
        }
      }
    }
    #expect(kept > 10)
    #expect(changed > 0)
  }

  @Test func withAPieceAtEachCheekSheStepsBackBeforeSheTurns() {
    // Two blocks just past her cheeks, either side of her head: her nose sweeps through one
    // whichever way she turns where she stands, and whichever way she walks round.
    let occupancy = Occupancy(spans: [
      Span(x: -0.09, z: -0.07, halfX: 0.03, halfZ: 0.03),
      Span(x: 0.09, z: -0.07, halfX: 0.03, halfZ: 0.03),
    ])
    let behind: Occupancy.Point = (0, 0.3)
    for sweep in [Double.pi, -.pi] {
      let inPlace = CatTurn.spotPoses(at: (0, 0), yaw: 0, sweep: sweep, shift: .zero, to: behind)
      #expect(occupancy.depth(along: inPlace, Self.body) > 0)
    }
    let turn = occupancy.turn(
      at: (0, 0), from: 0, toward: behind, outline: Self.body, pace: Self.usual)
    #expect(turn.depth == 0)
    guard case .onTheSpot(let shift) = turn.way else {
      Issue.record("she turned as she walked: \(turn)")
      return
    }
    // Back, away from the blocks, not toward them.
    #expect(shift.z > 0)
    #expect(occupancy.depth(along: poses(of: turn, at: (0, 0), yaw: 0, to: behind), Self.body) == 0)
  }

  @Test func boxedInSheTakesTheTurnThatGoesLeastDeep() {
    // A slot as long as she is and a little wider, closed at both ends: no turn round is clear.
    let occupancy = Occupancy(spans: [
      Span(x: 0, z: -0.15, halfX: 0.2, halfZ: 0.03), Span(x: 0, z: 0.13, halfX: 0.2, halfZ: 0.03),
      Span(x: -0.08, z: 0, halfX: 0.03, halfZ: 0.2), Span(x: 0.08, z: 0, halfX: 0.03, halfZ: 0.2),
    ])
    let behind: Occupancy.Point = (0, 0.05)
    let turn = occupancy.turn(
      at: (0, 0), from: 0, toward: behind, outline: Self.body, pace: Self.usual)
    #expect(turn.depth > 0 && turn.depth.isFinite)
    let inPlace = CatTurn.spotPoses(at: (0, 0), yaw: 0, sweep: .pi, shift: .zero, to: behind)
    #expect(turn.depth <= occupancy.depth(along: inPlace, Self.body))
    let again = occupancy.turn(
      at: (0, 0), from: 0, toward: behind, outline: Self.body, pace: Self.usual)
    #expect(again == turn)
  }

  /// Rooms rearranged at random: from every stop, facing each way, toward the first leg to every
  /// other stop, at her usual pace and her eager one, the turn goes no deeper than the walk alone
  /// did, at most a brush where she stands too tight to turn clear, and nearly straight behind a
  /// hair either way gives the same side.
  @Test(.timeLimit(.minutes(3)))
  func inARoomRearrangedAtRandomNoTurnGoesThroughAPiece() {
    var random = Lcg(state: 11)
    let pieces = DecorItem.all.filter {
      $0.mount == .floor && !$0.isFlat && ($0.base?.space ?? .living) == .living
    }.map(\.id)
    var turns = 0
    var walkAloneWentIn = 0
    var brushed = 0
    var faults: [String] = []
    // Two dozen rooms keep it well inside its time limit in a debug build.
    for round in 0..<24 {
      var layout = DecorLayout()
      var moves: [String] = []
      for _ in 0..<Int.random(in: 1...4, using: &random) {
        guard let item = pieces.randomElement(using: &random) else { continue }
        let placement = Placement(
          item: item, surface: .floor, u: Int.random(in: -9...9, using: &random),
          v: Int.random(in: -9...9, using: &random),
          eighthTurns: Int.random(in: 0..<8, using: &random))
        guard layout.verdict(placement) == .fits else { continue }
        layout = layout.putting(placement)
        moves.append("\(item) at \(placement.u), \(placement.v) turned \(placement.eighthTurns)")
      }
      let occupancy = layout.occupancy()
      let pace = round.isMultiple(of: 2) ? Self.usual : Self.eager
      let stops = stops(layout)
      for from in stops {
        for to in stops where from != to {
          guard let corners = occupancy.route(from: from, to: to) else { continue }
          let first = corners.first ?? to
          let heading = CatTurn.facing(from: from, to: first)
          for yaw in [heading + .pi - 0.01, heading + .pi + 0.01, heading + 2, heading - 1.2] {
            let turn = occupancy.turn(
              at: from, from: yaw, toward: first, outline: Self.body, pace: pace)
            turns += 1
            let way = poses(of: turn, at: from, yaw: yaw, to: first, pace: pace)
            let deep = occupancy.depth(along: way, Self.body)
            let alone = walkAlone(in: occupancy, at: from, yaw: yaw, to: first)
            if alone > Self.brush { walkAloneWentIn += 1 }
            if deep > 0 { brushed += 1 }
            if deep != turn.depth || deep > max(alone, 0) || deep > Self.slot {
              faults.append("\(moves): at \(from) from \(yaw) to \(first) \(turn), alone \(alone)")
            }
          }
          let hairLeft = occupancy.turn(
            at: from, from: heading + .pi - 0.01, toward: first, outline: Self.body, pace: pace)
          let hairRight = occupancy.turn(
            at: from, from: heading + .pi + 0.01, toward: first, outline: Self.body, pace: pace)
          if (hairLeft.sweep > 0) != (hairRight.sweep > 0) {
            faults.append("\(moves): at \(from) to \(first) the side swaps on a hair")
          }
        }
      }
    }
    #expect(turns > 1000)
    // The walk alone went into a piece often; a turn now brushes one only from a stop too tight to
    // turn in.
    #expect(walkAloneWentIn * 10 > turns)
    #expect(
      brushed * 2 < walkAloneWentIn,
      "\(brushed) brushed, \(walkAloneWentIn) went in alone of \(turns)")
    #expect(faults == [], "\(faults.count) faults:\n\(faults.prefix(8).joined(separator: "\n"))")
  }
}
