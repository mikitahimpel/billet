import Foundation
import Pet

/// How often the app sends her through each sequence, per hour the room is open: the app's own brain
/// (`CatBrainRunner`) and script (`NookiCatScript`) run over scripted days, as CatDirector drives them, with a
/// walk taking `walkSeconds`.
struct Frequency {
  struct Trip: Hashable {
    let from: NookiSpot
    let to: NookiSpot
  }

  struct Rest: Hashable {
    let at: NookiSpot
    let pose: NookiRestPose
  }

  struct Act: Hashable {
    let at: NookiSpot
    let act: NookiAct
  }

  private(set) var trips: [Trip: Double] = [:]
  private(set) var rests: [Rest: Double] = [:]
  private(set) var acts: [Act: Double] = [:]
  private(set) var hours: Double = 0

  /// A walk somewhere, about what her trips across the Home room take.
  private static let walkSeconds = 7.0
  /// CatDirector.thinkEvery.
  private static let thinkEvery = 0.25
  private static let seeds: [UInt64] = [1, 2, 3, 4]
  private static let midnight = 1_795_910_400.0

  /// Per hour, over `seeds` whole days of both partners about, with `spots` the room's places.
  init(spots: Set<NookiSpot>) {
    var counts = (trips: [Trip: Int](), rests: [Rest: Int](), acts: [Act: Int]())
    for seed in Self.seeds {
      Self.day(seed: seed, spots: spots, into: &counts)
      hours += 24
    }
    trips = counts.trips.mapValues { Double($0) / hours }
    rests = counts.rests.mapValues { Double($0) / hours }
    acts = counts.acts.mapValues { Double($0) / hours }
  }

  func trip(_ from: NookiSpot, _ to: NookiSpot) -> Double { trips[Trip(from: from, to: to)] ?? 0 }
  func rest(_ pose: NookiRestPose, at spot: NookiSpot) -> Double { rests[Rest(at: spot, pose: pose)] ?? 0 }
  func act(_ act: NookiAct, at spot: NookiSpot) -> Double { acts[Act(at: spot, act: act)] ?? 0 }
  /// Arrivals at `spot` from anywhere.
  func arrivals(at spot: NookiSpot) -> Double { trips.filter { $0.key.to == spot }.values.reduce(0, +) }

  private static func day(
    seed: UInt64, spots: Set<NookiSpot>,
    into counts: inout (trips: [Trip: Int], rests: [Rest: Int], acts: [Act: Int])
  ) {
    let available = spots.union([.home])
    let start = midnight + 3600 * 24 * Double(seed)
    let context = LifeContext(
      partners: ["a", "b"], utcOffset: 0, born: Date(timeIntervalSince1970: start - 30 * 86400))
    var runner = CatBrainRunner(
      events: events(from: start), now: start, context: context, seed: seed,
      room: NookiSpot.affordances(available))
    var script = NookiCatScript(spots: available)
    var body = NookiCatBody(moving: false, at: .home, rest: .sit)
    var arrives = 0.0
    var t = start
    while t < start + 24 * 3600 {
      runner.advance(to: t)
      if body.moving, t >= arrives { body.moving = false }
      let frame = runner.frame
      let mind = CatMind(frame.stack, hour: runner.brain.hour(at: t))
      for intent in script.next(frame, mind: mind, body: body, now: t) {
        switch intent {
        case .go(let spot, _):
          counts.trips[Trip(from: body.at, to: spot), default: 0] += 1
          body = NookiCatBody(moving: true, at: spot, rest: .sit)
          arrives = t + walkSeconds
        case .rest(let pose):
          if pose != body.rest { counts.rests[Rest(at: body.at, pose: pose), default: 0] += 1 }
          body.rest = pose
        case .act(let act):
          counts.acts[Act(at: body.at, act: act), default: 0] += 1
        case .look, .drowse: break
        }
      }
      t += thinkEvery
    }
  }

  /// Both partners about: a meal from each, pets through the day, notes, a game at dusk.
  private static func events(from start: Double) -> [LifeEvent] {
    let day: [(LifeEvent.Kind, String, Double)] = [
      (.feed, "a", -16), (.pet, "b", -10), (.note, "a", -3), (.feed, "a", 8), (.note, "b", 8.5), (.pet, "a", 9),
      (.note, "a", 12.2), (.pet, "b", 13), (.feed, "b", 18), (.play, "a", 19), (.play, "b", 19.3), (.note, "b", 21),
      (.pet, "a", 22),
    ]
    return day.enumerated().map { n, event in
      // Fixed ids, so the same seed gives the same day every run.
      let id = UUID(uuidString: String(format: "00000000-0000-0000-%04X-%012X", n, Int(start) % 0xFFFF_FFFF))!
      return LifeEvent(id: id, kind: event.0, by: event.1, at: Date(timeIntervalSince1970: start + event.2 * 3600))
    }
  }
}
