import Foundation
import simd

/// `cat-motion clips <folder>`: the standing rig's moves between rest poses as clips (`CatClip`) on its own
/// skeleton, `MochiStanding.<from>_to_<to>.clip.json`, for trying the one-body path before a body of its own exists.
enum ExportClips {
  static let fps: Float = 30

  /// The moves, as CatWalker makes them on the standing splat: lying down from sitting into a loaf.
  static let moves: [(from: String, to: String, a: CatWalker.Posture, b: CatWalker.Posture, seconds: Float)] = [
    ("sit", "loaf", .sit, .loaf, 1.4)
  ]

  static func main(_ arguments: [String], resources: URL) throws {
    guard let folder = arguments.first.map(URL.init(fileURLWithPath:)) else {
      print("usage: cat-motion clips <folder>")
      exit(2)
    }
    guard let bundle = Bundle(url: resources) else { throw CatRig.Failure.missing(resources.path) }
    let files = try CatRig.Files(named: "MochiStanding", drawn: false, in: bundle)
    let rig = try CatRig(files)
    let bones = files.rig.bones
    let parents = bones.map { bone in bone.parent.flatMap { name in bones.firstIndex { $0.name == name } } }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for move in moves {
      let count = Int((move.seconds * fps).rounded()) + 1
      let frames = (0..<count).map { frame -> [String: Any] in
        let u = Float(frame) / Float(count - 1)
        pose(rig, CatWalker.Posture.blend(move.a, move.b, u * u * (3 - 2 * u)))
        let world = rig.bonePoses
        var rotations: [[Float]] = []
        var translations: [[Float]] = []
        for (i, bone) in bones.enumerated() {
          let parent = parents[i].map { world[$0] } ?? Pose()
          let local = world[i].under(parent.inverse)
          let t = local.t - (bone.head - local.q.act(bone.head))
          rotations.append([local.q.imag.x, local.q.imag.y, local.q.imag.z, local.q.real])
          translations.append([t.x, t.y, t.z])
        }
        return ["rotations": rotations, "translations": translations]
      }
      let clip: [String: Any] = [
        "fps": fps, "from": move.from, "to": move.to, "bones": bones.map(\.name), "frames": frames,
      ]
      let url = folder.appending(path: "MochiStanding.\(move.from)_to_\(move.to).clip.json")
      try JSONSerialization.data(withJSONObject: clip).write(to: url)
      print(url.path)
    }
  }

  /// The rig in `posture`, standing still: CatWalker.pose without gait, breath or behaviour.
  private static func pose(_ rig: CatRig, _ s: CatWalker.Posture) {
    var p = rig.pose
    p.lift = s.lift
    p.back = s.back
    p.pitch = s.pitch
    p.bend = s.bend
    p.headSeat = s.seat
    p.headPitch = s.headPitch
    for (i, leg) in rig.legs.enumerated() {
      let offset = leg.fore ? s.fore : s.hind
      let split = leg.name == "leftHind" ? s.hindSplit.x : leg.name == "rightHind" ? s.hindSplit.y : 0
      p.feet[i] = leg.paw + SIMD3(0, offset.x, offset.y + split)
    }
    for i in p.tail.indices {
      p.tail[i].sway = s.sway[min(i, s.sway.count - 1)]
      p.tail[i].lift = s.tail[min(i, s.tail.count - 1)]
    }
    rig.pose = p
    rig.update(skinning: false)
  }
}
