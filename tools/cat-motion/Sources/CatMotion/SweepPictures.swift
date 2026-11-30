import CoreGraphics
import Foundation
import simd

/// The worst cases played again and drawn: a movie of the step (the room from above at her, left; the side
/// following her, right) with the piece drawn see-through over her and her points through it in red, and a
/// still of the deepest frame.
///
/// Her idle habits draw from the system's random numbers, so the replay goes about as deep, not exactly; each
/// picture says how deep the replay went.
struct SweepPictures {
  let resources: URL
  let renderer: SplatRenderer
  let cache: SolidCache
  let layouts: [SweepLayout]

  private static let panel = CGSize(width: 480, height: 540)
  /// The longest stretch of a step a movie shows, seconds round the deepest frame.
  private static let longestMovie: Float = 12

  func draw(_ cases: [SweepEvent], to folder: URL, into name: String = "worst") async throws {
    let pictures = folder.appending(path: name)
    try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
    var index: [String] = []
    for (rank, event) in cases.enumerated() {
      guard let layout = layouts.first(where: { $0.name == event.layout }),
        let run = SweepRun(
          layout, lively: event.lively == "off" ? nil : Sweep.livelySeed, resources: resources, cache: cache),
        let piece = run.obstacles.firstIndex(where: { $0.name == event.piece })
      else { continue }
      let name = String(format: "%02d", rank + 1)
      let movie = pictures.appending(path: "\(name).mp4")
      let recorder = try Recorder(
        url: movie, size: CGSize(width: Self.panel.width * 2, height: Self.panel.height), fps: 30)
      var deepest: (depth: Float, image: CGImage?) = (0, nil)
      var stepFrame = 0
      // From six seconds before the deepest frame.
      let first = max(0, Int(event.stepTime / SweepRun.dt) - 360)
      try run.play(until: event.step) { stage, step, points in
        guard step == event.step else { return }
        stepFrame += 1
        guard stepFrame >= first, Float(stepFrame - first) * SweepRun.dt < Self.longestMovie else { return }
        let depth = run.frames.last?.through.first { $0.obstacle == piece }?.depth ?? 0
        // Every other frame for the 30 fps movie, and any frame deeper than all before it for the still.
        let filmed = stepFrame.isMultiple(of: 2)
        guard filmed || depth > deepest.depth,
          let image = picture(stage, points, run.obstacles, piece, event, depth: depth)
        else { return }
        if filmed { recorder.add { $0.draw(image, in: CGRect(origin: .zero, size: recorder.size)) } }
        if depth >= deepest.depth { deepest = (depth, image) }
      }
      await recorder.finish()
      if let still = deepest.image { Picture.write(still, to: pictures.appending(path: "\(name).png")) }
      index.append(
        "\(name): \(event.scenario), \(event.phase), \(event.piece), \(event.layout), Lively \(event.lively): "
          + String(format: "%.0f mm in the sweep, %.0f mm in the replay", event.depth * 1000, deepest.depth * 1000))
      print("sweep: drew \(name) \(event.scenario) \(event.phase) \(event.piece)")
    }
    try (index.joined(separator: "\n") + "\n").write(
      to: pictures.appending(path: "index.txt"), atomically: true, encoding: .utf8)
  }

  private func picture(
    _ stage: Stage, _ points: [(point: SIMD3<Float>, through: Bool)], _ obstacles: [Obstacle], _ piece: Int,
    _ event: SweepEvent, depth: Float
  ) -> CGImage? {
    let at = stage.group.position
    let room = Camera(target: at + [0, 0.08, 0], from: [1, 0.82, 1], pixelsPerUnit: 900)
    let side = Camera(target: at + [0, 0.08, 0], from: [0, 0.15, 1], pixelsPerUnit: 1100)
    let size = CGSize(width: Self.panel.width * 2, height: Self.panel.height)
    let context = Picture.context(size)
    for (offset, camera) in [(CGFloat(0), room), (Self.panel.width, side)] {
      context.saveGState()
      context.translateBy(x: offset, y: 0)
      context.clip(to: CGRect(origin: .zero, size: Self.panel))
      context.setFillColor(CGColor(red: 0.93, green: 0.9, blue: 0.85, alpha: 1))
      context.fill(CGRect(origin: .zero, size: Self.panel))
      if let image = renderer.draw(stage.shown, camera: camera) {
        context.draw(image, in: CGRect(origin: .zero, size: Self.panel))
      }
      // The piece she is through darker, others within reach of her lighter.
      for (index, obstacle) in obstacles.enumerated() where index == piece || near(obstacle, at) {
        fill(obstacle, camera, alpha: index == piece ? 0.3 : 0.12, in: context)
      }
      context.setFillColor(CGColor(red: 0.9, green: 0.05, blue: 0.05, alpha: 1))
      for point in points where point.through {
        let p = camera.project(point.point, in: Self.panel)
        context.fillEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3))
      }
      context.restoreGState()
    }
    Picture.text(
      "\(event.scenario) · \(event.phase) · \(event.piece)", at: CGPoint(x: 10, y: 520), in: context)
    Picture.text(
      String(format: "%@ · Lively %@ · %.0f mm now", event.layout, event.lively, depth * 1000),
      at: CGPoint(x: 10, y: 502), size: 11, in: context)
    return context.makeImage()
  }

  /// The piece's faces, far to near, each shaded by how much it faces up, see-through over her.
  /// Within a cat's length of her origin.
  private func near(_ obstacle: Obstacle, _ at: SIMD3<Float>) -> Bool {
    all(at .>= obstacle.lo - 0.25) && all(at .<= obstacle.hi + 0.25)
  }

  private func fill(_ piece: Obstacle, _ camera: Camera, alpha: CGFloat, in context: CGContext) {
    let toward = SIMD3<Float>(camera.toCamera.columns.0.z, camera.toCamera.columns.1.z, camera.toCamera.columns.2.z)
    let faces = piece.facets.map { f -> (Facet, Float) in (f, simd_dot((f.0 + f.1 + f.2) / 3, toward)) }
      .sorted { $0.1 < $1.1 }
    for (f, _) in faces {
      let normal = simd_normalize(simd_cross(f.1 - f.0, f.2 - f.0))
      let light = 0.55 + 0.35 * abs(normal.y)
      context.setFillColor(CGColor(red: 0.45 * CGFloat(light), green: 0.38 * CGFloat(light), blue: 0.32 * CGFloat(light), alpha: alpha))
      let corners = [f.0, f.1, f.2].map { camera.project($0, in: Self.panel) }
      context.addLines(between: corners)
      context.closePath()
      context.fillPath()
    }
  }
}
