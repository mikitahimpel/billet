import Foundation
import Pet
import RealityKit
import simd

/// Mochi as the app builds her (CatRoom.buildCat), on a bare floor: her four splats, their rigs and
/// the walker that moves them, with no room, brain or camera around.
final class Stage {
  /// What the app's Bedroom draws her at.
  static let scale: Float = 0.68

  /// Points round her standing body on the floor, model units, x across and z along (her nose at -z): the nose,
  /// the cheeks, the shoulders, the flanks and the rump, a little inside her fur.
  static let outline: [SIMD2<Float>] = [
    [0, -0.17], [-0.04, -0.13], [0.04, -0.13], [-0.05, -0.06], [0.05, -0.06], [-0.05, 0.02], [0.05, 0.02],
    [-0.045, 0.08], [0.045, 0.08], [0, 0.1],
  ]

  let group = Entity()
  let walker: CatWalker
  let standing: CatRig
  let seated: CatRig
  let lying: [NookiRestPose: CatRig]
  /// With `CAT_ONE=<folder>`, her one body (`CatOneBody`) from MochiOne's files and clips in that folder.
  let one: CatOneBody?
  let floor: Float

  /// Sitting at `at` (the standing splat's origin) facing `yaw`. With `lyingBodies` she has her loaf
  /// and sleep splats, as on a phone that draws splats.
  init(resources: URL, at: SIMD3<Float>, yaw: Float, lyingBodies: Bool = true) throws {
    guard let bundle = Bundle(url: resources) else { throw CatRig.Failure.missing(resources.path) }
    standing = try CatRig(CatRig.Files(named: "MochiStanding", drawn: true, in: bundle))
    seated = try CatRig(CatRig.Files(named: "Mochi", drawn: true, in: bundle))
    var lying: [NookiRestPose: CatRig] = [:]
    if lyingBodies {
      for (pose, name) in [(NookiRestPose.loaf, "MochiLoaf"), (.sleep, "MochiSleep")] {
        let rig = try CatRig(CatRig.Files(named: name, drawn: true, in: bundle))
        rig.entity?.isEnabled = false
        lying[pose] = rig
      }
    }
    let oneFolder = ProcessInfo.processInfo.environment["CAT_ONE"].flatMap { Bundle(path: $0) }
    one = try oneFolder.map { try CatOneBody(CatOneBody.Files(named: "MochiOne", drawn: true, in: $0, clipsIn: $0)) }
    // CAT_HOLDS=1 has the seated and lying splats draw her while her one body holds their poses, as the Labs switch.
    let holds = one != nil && ProcessInfo.processInfo.environment["CAT_HOLDS"] == "1"
    // The walker keeps of these what her one body has no clips for, as in the app.
    self.lying = lying
    group.position = at
    floor = at.y
    walker = CatWalker(
      group: group, standing: standing, seated: seated, bodies: self.lying, one: one, holdBodies: holds,
      scale: Self.scale, rests: [yaw], wandering: false)
    // The brain drives her on a phone: no trips, naps, yawns or washing of her own.
    walker.directed = true
    // CAT_DISSOLVE=<seconds> tries her bodies dissolving into each other in place of the cut.
    if let seconds = ProcessInfo.processInfo.environment["CAT_DISSOLVE"].flatMap(Float.init) {
      walker.dissolve = seconds
    }
    // CAT_LIVELY=<seed> gives her an attention of her own, as the Labs switch does.
    if let seed = ProcessInfo.processInfo.environment["CAT_LIVELY"].flatMap(UInt64.init) {
      walker.liven(seed: seed)
    }
    walker.show()
  }

  /// Whoever watches her moves to `direction` from her, in the room.
  func watch(from direction: SIMD3<Float>) {
    walker.watch(simd_quatf.y(-walker.heading).act(direction * 3) / Self.scale)
  }

  var rigs: [(name: String, rig: CatRig)] {
    [("MochiStanding", standing), ("Mochi", seated)]
      + lying.map { ($0.key == .loaf ? "MochiLoaf" : "MochiSleep", $0.value) }
  }

  /// Every body she may be drawn with, by its splat's name.
  private var bodies: [(name: String, entity: Entity?)] {
    rigs.map { ($0.name, $0.rig.entity) } + (one.map { [("MochiOne", $0.entity)] } ?? [])
  }

  /// The bodies on show, each with its model-to-world transform.
  var shown: [(body: DrawnBody, toWorld: simd_float4x4)] {
    bodies.compactMap { name, entity in
      guard let entity, entity.isEnabled, let body = SplatLoader.drawn[name] else { return nil }
      return (body, toWorld(entity))
    }
  }

  /// How opaque each body on show is, in the order of `shown`.
  var opacities: [Float] {
    bodies.compactMap { name, entity in
      guard let entity, entity.isEnabled, SplatLoader.drawn[name] != nil else { return nil }
      return entity.components[OpacityComponent.self]?.opacity ?? 1
    }
  }

  /// Where the laser dot is, for the picture.
  var dot: SIMD3<Float>?
  /// Where a cue put whoever watches, as a direction from her; nil where the room view looks from.
  var viewer: SIMD3<Float>?

  var shownName: String { shown.first?.body.name ?? "none" }

  /// Model space of the standing splat to the room.
  var modelToWorld: simd_float4x4 {
    Transform(scale: .init(repeating: Self.scale), rotation: group.orientation, translation: group.position)
      .matrix
  }

  /// Every few of her opaque splats as the last skinning pass posed them, in the room.
  func bodyPoints() -> [SIMD3<Float>] {
    let every = 6
    let opaque: Float = 0
    var points: [SIMD3<Float>] = []
    for (body, toWorld) in shown {
      body.settle()
      // Her one body's splats take 12 floats in `moving` (their log scale too), the others 8.
      let floats = body.stride
      let moving = body.moving.contents().bindMemory(to: Float.self, capacity: floats * body.count)
      let still = body.still.contents().bindMemory(to: Float.self, capacity: 8 * body.count)
      for i in stride(from: 0, to: body.count, by: every) where still[8 * i + 3] > opaque {
        let at = toWorld * SIMD4(moving[floats * i], moving[floats * i + 1], moving[floats * i + 2], 1)
        points.append([at.x, at.y, at.z])
      }
    }
    return points
  }

  private func toWorld(_ entity: Entity) -> simd_float4x4 {
    modelToWorld * Transform(scale: entity.scale, rotation: entity.orientation, translation: entity.position).matrix
  }
}
