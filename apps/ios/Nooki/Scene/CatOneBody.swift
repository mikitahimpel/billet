import Foundation
import RealityKit
import simd

/// Mochi as one rigged body that changes pose by playing skeletal clips (`CatClip`), in place of a splat per pose.
/// Its rig may have any bones; `roles` in its `.rig.json` names which bone is her head, chest, hips, each ear, lid and
/// tail joint, a role without an entry being the bone of that name, and a role with no bone left still. Its model
/// space is the standing splat's, so it rests `mount` (usually zero) from her standing origin. Breath, blinks, the
/// head's look and the ears are laid over whatever the clips hold, the same `CatRig.Posture` the seated splat takes.
final class CatOneBody {
    nonisolated enum Failure: Error {
        case noClips(String)
    }

    /// A body's files read off the main actor: its rig, splat and skin as `CatRig.Files`, and its clips.
    nonisolated struct Files {
        let body: CatRig.Files
        let clips: [CatClip]

        /// The splat, skin and rig from `bundle` (a coat's, `CatCoat.bundle`), the clips from `clipsBundle`.
        init(named name: String, drawn: Bool, in bundle: Bundle = .main, clipsIn clipsBundle: Bundle = .main) throws {
            body = try CatRig.Files(named: name, drawn: drawn, in: bundle)
            clips = try CatClip.all(of: name, in: clipsBundle)
            guard !clips.isEmpty else { throw Failure.noClips(name) }
        }

        init(body: CatRig.Files, clips: [CatClip]) {
            self.body = body
            self.clips = clips
        }
    }

    /// The rest pose she starts in and, sitting, returns to.
    static let home = "sit"
    /// Her standing pose: the rig's rest, the standing splat's stance, which she walks on.
    static let stand = "stand"
    /// The loop she walks by, in place over her standing pose.
    static let walk = "walk"
    /// Seconds the walk takes to come in over her standing pose, and to go again once she stops.
    static let walkBlend: Float = 0.15
    /// Radians her spine bends, hips to neck, per radian a second she turns while walking: at her usual pace's
    /// fastest turn (2.5 rad/s) about 17 degrees, the front of her leading into the turn.
    static let bendPerTurn: Float = 0.12
    static let maxBend: Float = 0.4
    /// Seconds the bend takes to follow her turning, so a twitch of the path doesn't twitch her spine.
    static let bendLag: Float = 0.12

    private(set) var entity: Entity?
    let mount: SIMD3<Float>
    let library: ClipLibrary
    /// The rest pose she is in, or on her way to.
    private(set) var shown: String

    private let skinner: SplatSkinner?
    private var mesh: CatMeshRig?
    private let boneNames: [String]
    private let heads: [SIMD3<Float>]
    private let parents: [Int?]
    /// Bone indices with every parent before its children.
    private let order: [Int]
    private let hips, chest, head, earLeft, earRight: Int?
    private let lids: [(upper: Int, lower: Int)?]
    private let tail: [Int]
    /// The bones from the hips to the head, both left out, that share her bend.
    private let spine: [Int]
    /// Whether `chest` hangs below `hips`, so a move of the hips already carries it.
    private let chestUnderHips: Bool
    private var player: ClipPlayer
    private let walkCycle: BoundClip?
    /// Seconds into the walk loop, moved on by how far she goes rather than by time, so planted paws stay put.
    private var walkTime: Float = 0
    /// 0 standing, 1 walking.
    private var walkWeight: Float = 0
    /// Radians her spine bends into the turn, positive turning the way her yaw grows.
    private(set) var bend: Float = 0

    init(_ files: Files) throws {
        let rig = files.body.rig
        if let file = files.body.splat, let skin = files.body.skin {
            let splat = try SplatLoader.make(file)
            entity = splat.entity
            skinner = try SplatSkinner(splat, skin: skin)
        } else {
            entity = nil
            skinner = nil
        }
        mount = rig.mount ?? .zero
        let names = rig.bones.map(\.name)
        boneNames = names
        heads = rig.bones.map(\.head)
        parents = try rig.bones.map { bone in
            guard let parent = bone.parent else { return nil }
            guard let index = names.firstIndex(of: parent) else { throw CatRig.Failure.missing(parent) }
            return index
        }
        order = Self.parentsFirst(parents)
        let roles = rig.roles ?? [:]
        func role(_ name: String) -> Int? { names.firstIndex(of: roles[name] ?? name) }
        hips = role("hips")
        chest = role("chest")
        head = role("head")
        earLeft = role("earLeft")
        earRight = role("earRight")
        lids = [("lidLeft", "lidLeftLow"), ("lidRight", "lidRightLow")].map { upper, lower in
            guard let upper = role(upper), let lower = role(lower) else { return nil }
            return (upper, lower)
        }
        tail = (0..<8).compactMap { role("tail\($0)") }
        let parents = self.parents
        var ancestor = role("chest").flatMap { parents[$0] }
        while let at = ancestor, at != role("hips") { ancestor = parents[at] }
        chestUnderHips = role("hips") != nil && ancestor == role("hips")
        spine = Self.chain(from: role("head"), up: role("hips"), parents: parents)
        let bound = try files.clips.map { try BoundClip($0, bones: names) }
        library = ClipLibrary(clips: bound.filter { $0.speed == nil })
        walkCycle = bound.first { $0.speed != nil && $0.from == Self.walk }
        // Without a sitting pose she would sit in the rig's rest stance, standing, in the seated splat's place.
        guard let sitting = library.pose(Self.home) else { throw Failure.noClips(Self.home) }
        shown = Self.home
        player = ClipPlayer(sitting)
    }

    /// The bones above `bone` up to `top`, both left out; empty when `top` isn't above it.
    private static func chain(from bone: Int?, up top: Int?, parents: [Int?]) -> [Int] {
        var chain: [Int] = []
        var at = bone.flatMap { parents[$0] }
        while let index = at, index != top {
            chain.append(index)
            at = parents[index]
        }
        return at == nil ? [] : chain
    }

    private static func parentsFirst(_ parents: [Int?]) -> [Int] {
        var placed = Set<Int>()
        var order: [Int] = []
        while order.count < parents.count {
            let before = order.count
            for (i, parent) in parents.enumerated() where !placed.contains(i) && parent.map(placed.contains) ?? true {
                placed.insert(i)
                order.append(i)
            }
            // A loop of parents leaves the rest where they are rather than spinning here.
            if order.count == before { order += parents.indices.filter { !placed.contains($0) }; break }
        }
        return order
    }

    /// Whether clips lead from `start` (where she is, by default) to `pose`.
    func canGo(to pose: String, from start: String? = nil) -> Bool {
        library.route(from: start ?? shown, to: pose) != nil
    }

    /// Puts her in `pose` at once, as a clip holds it, for taking over from another body standing just so.
    func show(_ pose: String) {
        guard let held = library.pose(pose) else { return }
        player = ClipPlayer(held)
        shown = pose
    }

    /// Whether clips take her between sitting and standing, so the standing splat can take over from her and hand
    /// back on a frame where both stand alike.
    var stands: Bool { canGo(to: Self.stand, from: Self.home) && canGo(to: Self.home, from: Self.stand) }

    /// Whether she walks on this body: a walk loop to travel by, and clips up to standing and back down.
    var walks: Bool { walkCycle != nil && stands }

    /// Model units per second the walk loop was made for, when she walks on this body.
    var walkSpeed: Float? { walks ? walkCycle?.speed : nil }

    /// Whether a clip or a blend is under way.
    var isPlaying: Bool { player.isPlaying }

    /// Whether any of the walk loop still shows over her standing pose.
    var isWalking: Bool { walkWeight > 0 }

    /// Sets off for `pose` by the fewest clips; without a way there it eases into the pose where a clip holds it, and
    /// otherwise stays as it is. Changing course mid-clip, it turns back along the clip or finishes it, whichever
    /// reaches `pose` by fewer clips, so it never jumps.
    func go(to pose: String) {
        guard pose != shown else { return }
        if let segment = player.segment {
            let back = library.route(from: segment.start, to: pose)
            let on = library.route(from: segment.end, to: pose)
            if let back, back.count <= on?.count ?? .max {
                player.turnBack(then: back)
                shown = pose
                return
            }
            if let on {
                player.finish(then: on)
                shown = pose
                return
            }
        }
        if let route = library.route(from: shown, to: pose) {
            player.play(route)
        } else if let held = library.pose(pose) {
            player.hold(held)
        } else {
            return
        }
        shown = pose
    }

    /// Advances the clips by `dt` and poses every bone with `look` over them: the head's turn, ears, lids and tail
    /// sway about each bone's rest head, `chestMove` and `hipsMove` in model space. `still` scales the head's turn, as
    /// asleep. `skinning` off advances without moving the splat or mesh. `stride`, while she walks, is how far (model
    /// units) she went this frame: the walk loop comes in over whatever the clips hold and goes as far, and eases out
    /// once it is nil. `turn` is how fast she turns (radians a second, positive as her yaw grows); walking, her spine
    /// bends into it.
    func update(_ dt: Float, look: CatRig.Posture, still: Float = 1, skinning: Bool = true, paced: Bool = true,
                stride: Float? = nil, turn: Float = 0) {
        player.advance(dt)
        advanceWalk(dt, stride: stride)
        advanceBend(dt, turn: turn)
        guard skinning else { return }
        var pose = player.current
        if let walkCycle, walkWeight > 0 {
            let u = walkWeight * walkWeight * (3 - 2 * walkWeight)
            pose = pose.mix(walkCycle.sampleLoop(walkTime), u)
        }
        var local = pose.bones.indices.map { pose.bones[$0].pose(about: heads[$0]) }
        func over(_ bone: Int?, _ turn: simd_quatf, about pivot: SIMD3<Float>? = nil) {
            guard let bone else { return }
            local[bone] = Pose.about(pivot ?? heads[bone], turn).under(local[bone])
        }
        if !spine.isEmpty, bend != 0 {
            let share = simd_quatf.y(bend / Float(spine.count))
            for bone in spine { over(bone, share) }
        }
        over(head, .y(look.headYaw * still) * .x(look.headPitch * still) * .z(look.headRoll * still))
        over(earLeft, .y(-look.earTurnLeft) * .x(-look.earsBack) * .z(-look.earLeft))
        over(earRight, .y(look.earTurnRight) * .x(-look.earsBack) * .z(look.earRight))
        for (lid, shut) in zip(lids, [look.lidLeft, look.lidRight]) {
            guard let lid else { continue }
            over(lid.upper, .x(-CatRig.lidSwing.upper * shut))
            over(lid.lower, .x(CatRig.lidSwing.lower * shut), about: heads[lid.upper])
        }
        for (i, bone) in tail.enumerated() where i < look.tail.count {
            let j = look.tail[i]
            over(bone, .y(j.sway) * .x(-j.lift) * .z(j.lean))
        }
        var world = [Pose](repeating: Pose(), count: local.count)
        for bone in order {
            var posed = local[bone].under(parents[bone].map { world[$0] } ?? pose.root)
            if bone == hips { posed = posed.under(look.hipsMove) }
            if bone == chest {
                // The hips' move already reached the chest through them; the chest takes its own instead.
                if chestUnderHips { posed = posed.under(look.hipsMove.inverse) }
                posed = posed.under(look.chestMove)
            }
            world[bone] = posed
        }
        skinner?.run(world.map(DualQuat.init), paced: paced)
        mesh?.update(world)
    }

    private func advanceWalk(_ dt: Float, stride: Float?) {
        guard let walkCycle, let speed = walkCycle.speed else { return }
        let step = dt / Self.walkBlend
        walkWeight = stride == nil ? max(walkWeight - step, 0) : min(walkWeight + step, 1)
        if let stride { walkTime = (walkTime + stride / speed).truncatingRemainder(dividingBy: walkCycle.period) }
        // Setting off again she starts the loop from its first frame, near her standing pose.
        if walkWeight == 0 { walkTime = 0 }
    }

    private func advanceBend(_ dt: Float, turn: Float) {
        let u = walkWeight * walkWeight * (3 - 2 * walkWeight)
        let goal = u * min(max(Self.bendPerTurn * turn, -Self.maxBend), Self.maxBend)
        bend += (goal - bend) * min(dt / Self.bendLag, 1)
        if abs(bend) < 1e-4, goal == 0 { bend = 0 }
    }

    /// Draws it with `model`, a skinned mesh whose joints carry this rig's bone names (`CatMeshRig`), from now on.
    func wear(_ model: Entity) throws {
        mesh = try CatMeshRig(model, bones: boneNames)
        entity = model
    }
}
