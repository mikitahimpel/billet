import CoreGraphics
import DecorInterface
import Foundation
import Pet
import simd

// cat-motion sweep <out-dir> [--quick] [--only <text>[;<text>...]] [--part <k>/<n>] [--no-collect | --collect]
//   [--worst <n>] [--draw <text>] [--points <text>[;<text>...]] [--show <room>|<step>|<piece>[;...]]
// Every activity of hers at every piece, in every room of SweepLayouts, with Lively off and on a fixed seed, checked
// against the pieces' meshes. Each run's events land in <out-dir>/parts/<part>/; then all parts there are
// collected into the ranked report and pictures of the worst cases. `--part 2/8` plays every eighth room from the
// third, so a long sweep can be played a part at a time; `--no-collect` only plays, `--collect` only collects.
enum Sweep {
  /// The seed of the Lively cat runs: a fixed one, so a rerun plays the same attention.
  static let livelySeed: UInt64 = 9
  /// The sweep stops while the disk has less than this free, so a long run never fills it.
  static let leastFreeDisk: Int64 = 10_000_000_000

  /// One room played once, as the report needs it back.
  struct Played: Codable {
    let layout: String
    let lively: String
    let seconds: Float
    let steps: [String]
    let spots: [String]
  }

  static func main(_ arguments: [String], resources: URL, renderer: SplatRenderer) async throws {
    guard let path = arguments.first else {
      print("usage: cat-motion sweep <out-dir> [--quick] [--only <text>[;<text>...]] [--part <k>/<n>] [--no-collect | --collect]"
        + " [--worst <n>] [--draw <text>]")
      exit(2)
    }
    // Each room's line as it ends, also into a file.
    setvbuf(stdout, nil, _IOLBF, 0)
    let out = URL(fileURLWithPath: path)
    var layouts = SweepLayouts.all(arguments.contains("--quick") ? .quick : .full)
    if let only = value(after: "--only", in: arguments) {
      // Several names apart by ";".
      let names = only.split(separator: ";").map(String.init)
      layouts = layouts.filter { layout in names.contains { layout.name.contains($0) } }
    }
    if arguments.contains("--list") {
      // Each layout's name, and the pieces she has a place on in it, for --only and --show.
      for layout in layouts {
        let spots = layout.layout.catSpots().map { "\($0.use.rawValue): \($0.item)" }
        print("\(layout.name) | \(spots.joined(separator: ", "))")
      }
      return
    }
    let cache = SolidCache()
    if !arguments.contains("--collect") {
      let part = value(after: "--part", in: arguments)?.split(separator: "/").compactMap { Int($0) }
      let (k, n) = part?.count == 2 ? (part![0], part![1]) : (0, 1)
      let mine = layouts.enumerated().filter { $0.offset % n == k }.map(\.element)
      let folder = out.appending(path: "parts/\(k + 1)-of-\(n)")
      try play(mine, of: layouts.count, into: folder, resources: resources, cache: cache)
    }
    guard !arguments.contains("--no-collect") else { return }
    let worst = value(after: "--worst", in: arguments).flatMap(Int.init) ?? 8
    // Draws the worst findings whose "scenario · part · piece" has this text, instead of the worst overall.
    let draw = value(after: "--draw", in: arguments)
    if let shows = value(after: "--show", in: arguments) {
      let cases = shows.split(separator: ";").compactMap {
        show(String($0), layouts: layouts, resources: resources, cache: cache)
      }
      try await SweepPictures(resources: resources, renderer: renderer, cache: cache, layouts: layouts)
        .draw(cases, to: out, into: "shown")
      return
    }
    let report = try collect(out, layouts: layouts, cache: cache)
    if let texts = value(after: "--points", in: arguments) {
      for text in texts.split(separator: ";").map(String.init) {
        for event in report.worst(1, matching: text) {
          try points(event, layouts: layouts, resources: resources, cache: cache)
        }
      }
      return
    }
    try report.write(to: out)
    print(report.summary)
    try await SweepPictures(resources: resources, renderer: renderer, cache: cache, layouts: layouts)
      .draw(report.worst(worst, matching: draw), to: out)
  }

  private static func play(
    _ layouts: [SweepLayout], of total: Int, into folder: URL, resources: URL, cache: SolidCache
  ) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let events = try fresh(folder.appending(path: "events.jsonl"))
    let runs = try fresh(folder.appending(path: "runs.jsonl"))
    var frequencies: [Set<NookiSpot>: Frequency] = [:]
    let began = Date()
    for (index, layout) in layouts.enumerated() {
      guard freeDisk() > leastFreeDisk else {
        print("sweep: stopped, under \(leastFreeDisk / 1_000_000_000) GB free on the disk")
        break
      }
      for lively in [nil, livelySeed] {
        guard let run = SweepRun(layout, lively: lively, resources: resources, cache: cache) else {
          print("sweep: \(layout.name): no bed for her, left out")
          continue
        }
        let spots = Set(run.visits.spots.keys)
        let frequency = frequencies[spots] ?? Frequency(spots: spots)
        frequencies[spots] = frequency
        try run.play()
        let found = run.events(frequency)
        for event in found { events.write(try JSONEncoder().encode(event) + Data("\n".utf8)) }
        let seconds = Float(run.frames.count) * SweepRun.dt
        let played = Played(
          layout: layout.name, lively: lively.map { "seed \($0)" } ?? "off", seconds: seconds,
          steps: run.tour.steps.map(\.label), spots: spots.map(\.rawValue).sorted())
        runs.write(try JSONEncoder().encode(played) + Data("\n".utf8))
        print(String(
          format: "sweep %3d/%d (of %d) %@ lively %@: %d steps, %.0f s, %d events, deepest %.0f mm (%.0f s in)",
          index + 1, layouts.count, total, layout.name, lively.map { "\($0)" } ?? "off", run.tour.steps.count,
          seconds, found.count, (found.map(\.depth).max() ?? 0) * 1000, Date().timeIntervalSince(began)))
      }
    }
    try events.close()
    try runs.close()
  }

  /// Every part's events and runs under `out`, as one report.
  private static func collect(_ out: URL, layouts: [SweepLayout], cache: SolidCache) throws -> SweepReport {
    let parts = (try? FileManager.default.contentsOfDirectory(
      at: out.appending(path: "parts"), includingPropertiesForKeys: nil)) ?? []
    var events: [SweepEvent] = []
    var played: [Played] = []
    for part in parts.sorted(by: { $0.path < $1.path }) {
      events += try lines(part.appending(path: "events.jsonl"))
      played += try lines(part.appending(path: "runs.jsonl"))
    }
    // The pieces of every room played, so the report can say which meshes the check cannot fully judge.
    for name in Set(played.map(\.layout)) {
      _ = layouts.first { $0.name == name }?.layout.obstacles(cache)
    }
    var counts: [String: Int] = [:]
    for run in played {
      for label in Set(run.steps) { counts[label, default: 0] += 1 }
    }
    var frequencies: [Set<NookiSpot>: Frequency] = [:]
    for spots in Set(played.map { Set($0.spots.compactMap(NookiSpot.init(rawValue:))) }) {
      frequencies[spots] = Frequency(spots: spots)
    }
    return SweepReport(
      events: events, runs: played.map { ($0.layout, $0.lively, $0.steps.count, $0.seconds) }, played: counts,
      cache: cache, frequencies: frequencies)
  }

  /// A step to film whether or not she goes through anything in it: "<room>|<step>|<piece to show>", such as
  /// "as it comes|at home: sit|base-donutbed", with Lively off.
  private static func show(
    _ text: String, layouts: [SweepLayout], resources: URL, cache: SolidCache
  ) -> SweepEvent? {
    let parts = text.split(separator: "|").map(String.init)
    guard parts.count == 3, let layout = layouts.first(where: { $0.name == parts[0] }),
      let run = SweepRun(layout, lively: nil, resources: resources, cache: cache),
      let step = run.tour.steps.firstIndex(where: { $0.label == parts[1] })
    else {
      print("sweep: nothing to show for \(text)")
      return nil
    }
    // From the step's start: a movie runs up to six seconds before this and twelve in all.
    let start: Float = 6
    return SweepEvent(
      layout: layout.name, lively: "off", scenario: parts[1], phase: "", piece: parts[2], depth: 0, bodyDepth: 0,
      duration: 0, points: 0, time: 0, frame: 0, stepTime: start, step: step, perHour: 0)
  }

  /// Plays `event` again and prints, at its deepest frame, her points inside its piece in her own frame (y up,
  /// -z ahead as the walker's heading 0 faces, metres from her origin) with how deep each is: which part of her
  /// goes in, and how far a seat or stop would have to move to keep it out.
  private static func points(
    _ event: SweepEvent, layouts: [SweepLayout], resources: URL, cache: SolidCache
  ) throws {
    guard let layout = layouts.first(where: { $0.name == event.layout }),
      let run = SweepRun(layout, lively: event.lively == "off" ? nil : livelySeed, resources: resources, cache: cache),
      let piece = run.obstacles.first(where: { $0.name == event.piece })
    else { return }
    print("\(event.scenario) · \(event.phase) · \(event.piece) · \(event.layout) · Lively \(event.lively)")
    try run.play(until: event.step) { stage, _, checked in
      guard run.frames.count - 1 == event.frame else { return }
      let origin = stage.group.position
      let toLocal = stage.group.orientation.inverse
      print(String(format: "origin %.3f %.3f %.3f", origin.x, origin.y, origin.z))
      let inside = checked.compactMap { p -> (SIMD3<Float>, Float, Float)? in
        guard let hit = piece.probe(p.point), hit.depth > SweepCheck.through else { return nil }
        return (toLocal.act(p.point - origin), hit.depth, hit.toTop)
      }.sorted { $0.1 > $1.1 }
      print("\(inside.count) points inside; x, y up, z (ahead is -z), then depth and to the top, mm")
      for (local, depth, toTop) in inside.prefix(40) {
        print(String(
          format: "%6.0f %6.0f %6.0f   %4.0f %4.0f", local.x * 1000, local.y * 1000, local.z * 1000, depth * 1000,
          toTop * 1000))
      }
    }
  }

  private static func lines<T: Decodable>(_ url: URL) throws -> [T] {
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    return try text.split(separator: "\n").map { try JSONDecoder().decode(T.self, from: Data($0.utf8)) }
  }

  private static func fresh(_ url: URL) throws -> FileHandle {
    try? FileManager.default.removeItem(at: url)
    FileManager.default.createFile(atPath: url.path, contents: nil)
    return try FileHandle(forWritingTo: url)
  }

  private static func value(after flag: String, in arguments: [String]) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
  }

  private static func freeDisk() -> Int64 {
    let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityKey])
    return Int64(values?.volumeAvailableCapacity ?? Int.max)
  }
}
