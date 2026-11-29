import CoreGraphics
import DecorInterface
import Foundation
import Pet
import simd

// cat-motion sweep <out-dir> [--quick] [--only <text>] [--worst <n>]
// Every activity of hers at every piece, in every room of SweepLayouts, with Lively off and on a fixed seed, checked
// against the pieces' meshes; writes the ranked report, the events and pictures of the worst cases to <out-dir>.
enum Sweep {
  /// The seed of the Lively cat runs: a fixed one, so a rerun plays the same attention.
  static let livelySeed: UInt64 = 9
  /// The sweep stops while the disk has less than this free, so a long run never fills it.
  static let leastFreeDisk: Int64 = 8_000_000_000

  static func main(_ arguments: [String], resources: URL, renderer: SplatRenderer) async throws {
    guard let path = arguments.first else {
      print("usage: cat-motion sweep <out-dir> [--quick] [--only <text>] [--worst <n>]")
      exit(2)
    }
    let out = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let quick = arguments.contains("--quick")
    let only = value(after: "--only", in: arguments)
    let worst = value(after: "--worst", in: arguments).flatMap(Int.init) ?? 8
    var layouts = SweepLayouts.all(quick ? .quick : .full)
    if let only { layouts = layouts.filter { $0.name.contains(only) } }

    let cache = SolidCache()
    var frequencies: [Set<NookiSpot>: Frequency] = [:]
    var events: [SweepEvent] = []
    var runs: [(layout: String, lively: String, steps: Int, seconds: Float)] = []
    var played: [String: Int] = [:]
    let log = out.appending(path: "events.jsonl")
    try? FileManager.default.removeItem(at: log)
    FileManager.default.createFile(atPath: log.path, contents: nil)
    let writer = try FileHandle(forWritingTo: log)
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
        events += found
        for label in Set(run.tour.steps.map(\.label)) { played[label, default: 0] += 1 }
        for event in found { writer.write(try JSONEncoder().encode(event) + Data("\n".utf8)) }
        runs.append((layout.name, lively.map { "seed \($0)" } ?? "off", run.tour.steps.count,
                     Float(run.frames.count) * SweepRun.dt))
        let deepest = found.map(\.depth).max() ?? 0
        print(String(
          format: "sweep %3d/%d %@ lively %@: %d steps, %.0f s, %d events, deepest %.0f mm (%.0f s in)",
          index + 1, layouts.count, layout.name, lively.map { "\($0)" } ?? "off", run.tour.steps.count,
          Float(run.frames.count) * SweepRun.dt, found.count, deepest * 1000, Date().timeIntervalSince(began)))
      }
    }
    try writer.close()
    let report = SweepReport(
      events: events, runs: runs, played: played, cache: cache, frequencies: frequencies)
    try report.write(to: out)
    print(report.summary)
    try await SweepPictures(resources: resources, renderer: renderer, cache: cache, layouts: layouts)
      .draw(report.worst(worst), to: out)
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
