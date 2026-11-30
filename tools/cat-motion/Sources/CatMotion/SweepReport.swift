import Foundation
import Pet

/// The sweep's findings ranked: each kind of pass-through (a step's part through a piece) by the deepest any room
/// took her, with the room, how long, in how many runs it happens and how often the app plays that step.
struct SweepReport {
  struct Finding: Codable {
    let scenario: String
    let phase: String
    let piece: String
    /// The deepest run of it.
    let worst: SweepEvent
    /// Runs (a room with Lively off or on) it happens in, of the runs that play this step.
    let runs: Int
    let ofRuns: Int
    /// Over its runs: the median depth, metres.
    let medianDepth: Float
  }

  let events: [SweepEvent]
  let findings: [Finding]
  let runs: [(layout: String, lively: String, steps: Int, seconds: Float)]
  let cache: SolidCache
  let frequencies: [Set<NookiSpot>: Frequency]

  /// Findings shallower than this are listed in the data, not the report's table.
  private static let tableDepth: Float = 0.01

  init(
    events: [SweepEvent], runs: [(layout: String, lively: String, steps: Int, seconds: Float)],
    played: [String: Int], cache: SolidCache, frequencies: [Set<NookiSpot>: Frequency]
  ) {
    self.events = events
    self.runs = runs
    self.cache = cache
    self.frequencies = frequencies
    let groups = Dictionary(grouping: events) { "\($0.scenario)|\($0.phase)|\($0.piece)" }
    findings = groups.values.compactMap { group -> Finding? in
      guard let worst = group.max(by: { ($0.through, $0.depth) < ($1.through, $1.depth) }) else { return nil }
      let perRun = Dictionary(grouping: group) { "\($0.layout)|\($0.lively)" }.values.map { $0.map(\.through).max() ?? 0 }
        .sorted()
      return Finding(
        scenario: worst.scenario, phase: worst.phase, piece: worst.piece, worst: worst, runs: perRun.count,
        ofRuns: max(played[worst.scenario] ?? 0, perRun.count), medianDepth: perRun[perRun.count / 2])
    }.sorted { ($0.worst.through, $0.worst.depth) > ($1.worst.through, $1.worst.depth) }
  }

  /// The deepest findings, one for each piece in each room: the same piece in the same room again and again (each
  /// step that passes it) would fill the pictures with one case.
  func worst(_ count: Int, matching text: String? = nil) -> [SweepEvent] {
    let chosen = findings.filter { f in text.map { "\(f.scenario) · \(f.phase) · \(f.piece)".contains($0) } ?? true }
    var seen: Set<String> = []
    var picked: [SweepEvent] = []
    for finding in chosen where picked.count < count {
      let key = "\(finding.piece)|\(finding.worst.layout)"
      guard !seen.contains(key) else { continue }
      seen.insert(key)
      picked.append(finding.worst)
    }
    return picked
  }

  var summary: String {
    let deep = findings.filter { $0.worst.through >= Self.tableDepth }.count
    return "sweep: \(runs.count) runs, \(events.count) events, \(findings.count) kinds, \(deep) deeper than "
      + "\(Int(Self.tableDepth * 1000)) mm"
  }

  func write(to folder: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(findings).write(to: folder.appending(path: "findings.json"))
    try csv.write(to: folder.appending(path: "findings.csv"), atomically: true, encoding: .utf8)
    try markdown.write(to: folder.appending(path: "report.md"), atomically: true, encoding: .utf8)
  }

  private static let limits = [
    "Splat centres only, every third one: a splat's spread (a few mm of fur) is not counted, and a thin part of "
      + "her (a whisker, the tail's tip) can slip between the points checked.",
    "Meshes are rigid: a cushion that would give under her counts as solid below the 15 mm she may sink.",
    "Meshes that are no closed shell (listed above) have their inside voted by rays on three axes; a depth there "
      + "can be off by the size of the hole.",
    "Her places and ways are mirrored from DioramaScene.arrange and RoomController+Decor (app target): a change "
      + "there that is not made in SweepVisits.swift goes unseen.",
    "Her idle habits and her gait's small wander draw from the system's random numbers: two runs of a room differ "
      + "by a few mm, and a replayed picture goes about as deep as the sweep, not exactly.",
    "The rooms are a sample: three places for each piece she uses or the room owns, one for each other shop piece, "
      + "twelve random rearrangements. A placement not in the sample is not judged.",
    "How often comes from the app's brain and script over four simulated days of a busy pair, not from players. "
      + "Mischief hints, school tricks, games, the laser and the partner's live touches are not in it.",
    "Not played: the Bedroom, the laser chase, the games, a piece moved while she walks, and a seat the room drops "
      + "from her visits (no clear takeoff), which she never jumps onto.",
    "Not seen as the phone draws her: no RealityKit shading, no frame pacing; the walls are planes at x and z "
      + "-0.5 and the floor a plane at 0.014, as DioramaScene builds them.",
  ]

  private func table(_ rows: [(offset: Int, element: Finding)], into lines: inout [String]) {
    lines.append(
      "| # | scenario | part | piece | body mm | any mm | median | for s | runs | per hour | worst room | Lively |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for (i, f) in rows {
      let w = f.worst
      lines.append(
        "| \(i + 1) | \(w.scenario) | \(w.phase) | \(w.piece) | \(mm(w.through)) | \(mm(w.depth)) | "
          + "\(mm(f.medianDepth)) | " + String(format: "%.2f", w.duration) + " | \(f.runs)/\(f.ofRuns) | "
          + String(format: "%.2f", w.perHour) + " | \(w.layout) | \(w.lively) |")
    }
  }

  private func mm(_ metres: Float) -> String { String(format: "%.0f", metres * 1000) }

  private var csv: String {
    let head = "rank,scenario,phase,piece,body_mm,any_mm,median_body_mm,duration_s,runs,of_runs,per_hour,layout,lively,time_s"
    let rows = findings.enumerated().map { i, f in
      let w = f.worst
      return [
        "\(i + 1)", w.scenario, w.phase, w.piece, mm(w.through), mm(w.depth), mm(f.medianDepth), String(format: "%.2f", w.duration),
        "\(f.runs)", "\(f.ofRuns)", String(format: "%.3f", w.perHour), w.layout, w.lively, String(format: "%.2f", w.time),
      ].map { "\"\($0.replacingOccurrences(of: "\"", with: "'"))\"" }.joined(separator: ",")
    }
    return ([head] + rows).joined(separator: "\n") + "\n"
  }

  private var markdown: String {
    var lines: [String] = []
    let seconds = runs.map(\.seconds).reduce(0, +)
    let layouts = Set(runs.map(\.layout)).count
    lines.append("# Where the cat passes through things")
    lines.append("")
    lines.append(
      "\(runs.count) runs: \(layouts) rooms, each with Lively off and Lively seed \(Sweep.livelySeed); "
        + String(format: "%.0f", seconds / 60) + " minutes of her at 60 frames a second. Pieces are "
        + "\(PieceShapes.source).")
    lines.append("")
    lines.append("## The rule")
    lines.append("")
    lines.append(
      "- Every \(SweepCheck.every)rd opaque splat of hers (opacity over a half), skinned as the app skins it, is "
        + "checked every frame against each piece's mesh, the room's fixed furniture, the two walls, their "
        + "baseboards and the floor.")
    lines.append(
      "- Depth is the distance from the point to the nearest surface of what it is in (a "
        + "\(Int(SolidField.step * 1000)) mm grid, good to about 2 mm).")
    lines.append(
      "- **Allowed contact:** a point of her underside (the lowest \(Int(SweepCheck.undersideShare * 100)) % of "
        + "each body as its splat file has it: the paws standing and sitting, the belly and flank lying) up to "
        + "\(mm(SweepCheck.sink)) mm under the top of what it is in, while she stands on that top (her origin no "
        + "lower than \(mm(SweepCheck.sink)) mm under it).")
    lines.append(
      "- **Passing through:** any other point deeper than \(mm(SweepCheck.through)) mm, in a frame with at least "
        + "\(SweepCheck.fewestPoints) such points in the same thing. Duration counts those frames.")
    lines.append(
      "- **Per hour:** how often the app's brain and script send her through that step, per hour the room is "
        + "open, over four simulated days with both partners about (Frequency.swift). 0 means the brain never "
        + "chose it in those days, not that it cannot happen.")
    lines.append("")
    lines.append("## Her body through something, deeper than \(mm(Self.tableDepth)) mm")
    lines.append("")
    lines.append(
      "Ranked by how deep a part of her other than her paws and belly went in (body mm); any mm counts her "
        + "underside too; median is over the runs it happens in.")
    lines.append("")
    table(findings.enumerated().filter { $0.element.worst.through >= Self.tableDepth }, into: &lines)
    lines.append("")
    lines.append("## Only her paws or belly, sunk more than \(mm(SweepCheck.sink)) mm, deeper than \(mm(Self.tableDepth)) mm")
    lines.append("")
    lines.append(
      "Her underside deeper into what she stands or lies on than she may sink, or into a low piece she walks "
        + "over at floor height; nothing else of her is in it.")
    lines.append("")
    table(
      findings.enumerated().filter { $0.element.worst.through < Self.tableDepth && $0.element.worst.depth >= Self.tableDepth },
      into: &lines)
    lines.append("")
    lines.append("## By piece")
    lines.append("")
    lines.append("| piece | kinds | deepest body mm | steps per hour through it |")
    lines.append("|---|---|---|---|")
    for (piece, group) in Dictionary(grouping: findings, by: \.piece).sorted(by: {
      ($0.value.map(\.worst.through).max() ?? 0) > ($1.value.map(\.worst.through).max() ?? 0)
    }) {
      let perHour = Dictionary(grouping: group, by: \.scenario).values.compactMap { $0.first?.worst.perHour }
        .reduce(0, +)
      lines.append(
        "| \(piece) | \(group.count) | \(mm(group.map(\.worst.through).max() ?? 0)) | "
          + String(format: "%.2f", perHour) + " |")
    }
    lines.append("")
    lines.append("## How often the app plays each step (room as it comes)")
    lines.append("")
    if let frequency = frequencies.min(by: { $0.key.count < $1.key.count })?.value {
      lines.append("| step | per hour |")
      lines.append("|---|---|")
      for (trip, rate) in frequency.trips.sorted(by: { $0.value > $1.value }) {
        lines.append("| \(trip.from) → \(trip.to) | " + String(format: "%.2f", rate) + " |")
      }
      for (rest, rate) in frequency.rests.sorted(by: { $0.value > $1.value }) {
        lines.append("| at \(rest.at): \(rest.pose) | " + String(format: "%.2f", rate) + " |")
      }
      for (act, rate) in frequency.acts.sorted(by: { $0.value > $1.value }) where SweepTour.acts.contains(act.act) {
        lines.append("| at \(act.at): \(act.act) | " + String(format: "%.2f", rate) + " |")
      }
    }
    lines.append("")
    if !cache.failures.isEmpty || !cache.openParts.filter({ $0.value > 0 }).isEmpty {
      lines.append("## Pieces the check cannot fully judge")
      lines.append("")
      for (piece, why) in cache.failures.sorted(by: { $0.key < $1.key }) { lines.append("- \(piece): no mesh (\(why))") }
      for (piece, open) in cache.openParts.sorted(by: { $0.key < $1.key }) where open > 0 {
        lines.append("- \(piece): \(open) mesh parts are no closed shell; their inside is voted by rays and may be off")
      }
      lines.append("")
    }
    lines.append("## What the sweep cannot judge")
    lines.append("")
    lines.append(contentsOf: Self.limits.map { "- \($0)" })
    lines.append("")
    lines.append("## Runs")
    lines.append("")
    for run in runs {
      lines.append("- \(run.layout), Lively \(run.lively): \(run.steps) steps, " + String(format: "%.0f s", run.seconds))
    }
    return lines.joined(separator: "\n") + "\n"
  }
}

extension SweepEvent {
  /// How deep her body other than her underside went; an event from before the split counts whole.
  var through: Float { bodyDepth ?? depth }
}
