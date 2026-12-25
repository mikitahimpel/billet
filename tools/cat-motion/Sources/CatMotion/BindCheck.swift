import Foundation
import Metal
import simd

/// cat-motion bind-check: poses MochiOne's mesh by a made-up turn of every bone, runs the app's bound skinning passes
/// once, and writes the bones (8 floats each) and the skinned splats (12 floats each) to bind-bones.bin and
/// bind-splats.bin, for tools/cat-motion/bind_check.py to compare with night/fur/bindfile.py's own posing.
enum BindCheck {
  @MainActor static func main(resources: URL, out: URL) throws {
    guard let bundle = Bundle(url: resources) else { throw SplatLoader.Failure.missing(resources.path) }
    let files = try CatRig.Files(named: "MochiOne", drawn: true, in: bundle)
    guard let file = files.splat, let skin = files.skin, let binding = files.binding else {
      throw SplatLoader.Failure.missing("MochiOne.bind")
    }
    // BIND_TURN=<radians>: how far each bone turns at most; real poses bend at a few joints, not all of them.
    let reach = ProcessInfo.processInfo.environment["BIND_TURN"].flatMap(Float.init) ?? 0.6
    var random = SystemRandomNumberGenerator()
    let poses = files.rig.bones.map { bone in
      let axis = simd_normalize(SIMD3<Float>.random(in: -1...1, using: &random))
      let turn = simd_quatf(angle: Float.random(in: -reach...reach, using: &random), axis: axis)
      var pose = Pose.about(bone.head, turn)
      pose.t += SIMD3<Float>.random(in: -0.01...0.01, using: &random)
      return pose
    }
    let bones = poses.map(DualQuat.init)
    let splat = try SplatLoader.make(file, scaleMoves: true)
    let skinner = try SplatSkinner(splat, skin: skin, binding: binding)
    skinner.run(bones, paced: false)
    guard let body = SplatLoader.drawn["MochiOne"] else { return }
    body.settle()
    let floats = body.moving.contents().bindMemory(to: Float.self, capacity: 12 * body.count)
    try Data(bytes: floats, count: 48 * body.count).write(to: out.appending(path: "bind-splats.bin"))
    try bones.withUnsafeBytes { try Data($0).write(to: out.appending(path: "bind-bones.bin")) }
    print("bind-check: \(bones.count) bones, \(body.count) splats, \(binding.triangleCount) triangles → \(out.path)")
    let boneSplat = try SplatLoader.make(file)
    let boneSkinner = try SplatSkinner(boneSplat, skin: skin)
    print(String(format: "GPU ms a pass on this Mac: bound %.3f, bones %.3f", gpuTime(skinner, poses), gpuTime(boneSkinner, poses)))
    let one = try CatOneBody(CatOneBody.Files(named: "MochiOne", drawn: true, in: bundle, clipsIn: bundle))
    let still = CatRig.Posture(tail: [], feet: [])
    for pose in [CatOneBody.home, "loaf", "sleep", CatOneBody.stand] {
      one.show(pose)
      var times: [Double] = []
      for k in 0..<9 {
        var look = still
        look.headYaw = 0.02 * Float(k)
        one.update(1 / 60, look: look, paced: false)
        SplatLoader.drawn.values.forEach { $0.settle() }
        Thread.sleep(forTimeInterval: 0.02)
        times.append(SplatSkinner.stats.withLock { $0.milliseconds })
      }
      print(String(format: "GPU ms in her %@: %.3f", pose, times.sorted()[times.count / 2]))
    }
  }

  /// The median GPU time of a pass over a few, each to bones turned a little further so none is skipped.
  @MainActor private static func gpuTime(_ skinner: SplatSkinner, _ poses: [Pose]) -> Double {
    var times: [Double] = []
    for k in 1...15 {
      let nudge = Pose.about(.zero, simd_quatf(angle: Float(k) * 0.01, axis: [0, 1, 0]))
      skinner.run(poses.map { DualQuat($0.under(nudge)) }, paced: false)
      SplatLoader.drawn.values.forEach { $0.settle() }
      Thread.sleep(forTimeInterval: 0.02)
      times.append(SplatSkinner.stats.withLock { $0.milliseconds })
    }
    return times.sorted()[times.count / 2]
  }
}
