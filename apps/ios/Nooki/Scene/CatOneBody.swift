import Foundation
import Pet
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
        let holds: [String: Hold]
        let bedTails: BedTails?

        /// The splat, skin and rig from `bundle` (a coat's, `CatCoat.bundle`), the clips, `<name>.holds.json` and
        /// `<name>.bedTails.json` from `clipsBundle`.
        init(named name: String, drawn: Bool, in bundle: Bundle = .main, clipsIn clipsBundle: Bundle = .main) throws {
            body = try CatRig.Files(named: name, drawn: drawn, in: bundle)
            clips = try CatClip.all(of: name, in: clipsBundle)
            guard !clips.isEmpty else { throw Failure.noClips(name) }
            holds = try clipsBundle.url(forResource: "\(name).holds", withExtension: "json").map {
                try JSONDecoder().decode([String: Hold].self, from: Data(contentsOf: $0))
            } ?? [:]
            bedTails = try clipsBundle.url(forResource: "\(name).bedTails", withExtension: "json").map {
                try JSONDecoder().decode(BedTails.self, from: Data(contentsOf: $0))
            }
        }

        init(body: CatRig.Files, clips: [CatClip], holds: [String: Hold] = [:], bedTails: BedTails? = nil) {
            self.body = body
            self.clips = clips
            self.holds = holds
            self.bedTails = bedTails
        }
    }

    /// Her tail laid over a bed's rim in each rest pose she takes there (mochi-base `fur/bed_tail.py`): in the shared
    /// poses it lies curled at the level she sits on, and in a bed whose floor is lower than its rim (the donut, the
    /// cat bed) that runs it into the rim behind her. Per bed (its catalogue id) and pose, the tail bones' rotations
    /// as a clip gives them.
    nonisolated struct BedTails: Decodable, Equatable {
        let bones: [String]
        let beds: [String: [String: [SIMD4<Float>]]]
        /// Per bed and pose, how far her body is lifted there (model metres): in the donut, onto its rim with her fore
        /// paws, so the ring doesn't cut her in half.
        var lifts: [String: [String: Float]]?
    }

    /// Where the splat made for one of her rest poses lies over that pose of this body, in this body's model space:
    /// turned about +Y by `yawDegrees` about its own origin, then moved by `shift`.
    nonisolated struct Hold: Decodable, Equatable {
        let model: String
        let yawDegrees: Float
        let shift: SIMD3<Float>

        var yaw: Float { yawDegrees * .pi / 180 }

        private enum CodingKeys: String, CodingKey {
            case model
            case yawDegrees = "yaw_degrees"
            case shift
        }
    }

    /// Where the splat for each rest pose lies over her, by pose; a pose without one keeps that splat at its mount.
    let holds: [String: Hold]

    /// The rest pose she starts in and, sitting, returns to.
    static let home = "sit"
    /// Her standing pose, which she walks on: relaxed, a little lower than the rig's rest on bent legs.
    static let stand = "stand"
    /// The loop she walks by, in place over her standing pose.
    static let walk = "walk"
    /// The gallop she runs by in place, faster than the walk, over her standing pose.
    static let run = "run"
    /// Seconds the walk takes to come in over her standing pose, and to go again once she stops.
    static let walkBlend: Float = 0.15
    /// Seconds the walking bend takes to follow her turning, so a twitch of the path doesn't twitch her spine.
    static let bendLag: Float = 0.12
    /// Turns on the spot smaller than this (radians) she makes by stepping round, without a turn clip.
    static let leastClipTurn: Float = .pi / 4

    private(set) var entity: Entity?
    let mount: SIMD3<Float>
    let library: ClipLibrary
    /// The rest pose she is in, or on her way to.
    private(set) var shown: String
    /// Each bone's move from its rest, model space, as last skinned: what her mesh and splats were posed by.
    private(set) var bones: [Pose] = []

    private let skinner: SplatSkinner?
    /// The hip fold's pose-space shapes, weighed each frame by how her thighs and shins are turned.
    private let correctives: SplatCorrectives?
    private var mesh: CatMeshRig?
    private let boneNames: [String]
    private let heads: [SIMD3<Float>]
    private let parents: [Int?]
    /// Bone indices with every parent before its children.
    private let order: [Int]
    private let hips, chest, head, earLeft, earRight: Int?
    private let lids: [(upper: Int, lower: Int)?]
    private let tail: [Int]
    /// Whether `chest` hangs below `hips`, so a move of the hips already carries it.
    private let chestUnderHips: Bool
    private var player: ClipPlayer
    private let walkCycle: BoundClip?
    /// Seconds into the walk loop, moved on by how far she goes rather than by time, so planted paws stay put.
    private var walkTime: Float = 0
    /// 0 standing, 1 walking.
    private var walkWeight: Float = 0
    private let runCycle: BoundClip?
    private var runTime: Float = 0
    /// 0 walking, 1 running: how much of the gallop shows over the walk, by how fast she goes.
    private(set) var runShare: Float = 0    /// Her back, neck, head and tail bent to her left as she walks a curve, and the turn rate it is bent at.
    private let bendPose: (bones: [(index: Int, q: simd_quatf)], rate: Float)?
    /// How much of her look (head turn, tail sway) shows over the clips: none while an action clip moves them itself.
    private var looking: Float = 1
    /// Seconds her look takes to give way to an action clip, and to come back after.
    static let lookHandover: Float = 0.2
    /// How far into her bend pose she is: 1 bent left as far as it goes, -1 as far right.
    private(set) var bend: Float = 0
    /// Her moves by `CatAction` raw value, each from its base pose to where it ends.
    private let actions: [String: BoundClip]
    /// Her turns on the spot, left and right, each with the point (model space, on the floor) it turns her about.
    private let turnClips: [(clip: BoundClip, angle: Float, pivot: SIMD2<Float>)]
    /// The turn under way: its clip, how far to scale its turning, and seconds in.
    private var turning: Turning?

    private struct Turning {
        let clip: BoundClip
        let pivot: SIMD2<Float>
        let scale: Float
        var time: Float = 0
    }

    init(_ files: Files) throws {
        let rig = files.body.rig
        holds = files.holds
        if let file = files.body.splat, let skin = files.body.skin {
            let splat = try SplatLoader.make(file, scaleMoves: files.body.binding != nil)
            entity = splat.entity
            skinner = try SplatSkinner(splat, skin: skin, binding: files.body.binding)
        } else {
            entity = nil
            skinner = nil
        }
        correctives = files.body.binding?.correctives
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
        let bound = try files.clips.map { try BoundClip($0, bones: names) }
        let ways = bound.filter { $0.speed == nil && $0.turn == nil && $0.bend == nil && $0.action == nil }
        library = ClipLibrary(clips: ways)
        bedTails = Self.bedTails(files.bedTails, bones: rig.bones.map(\.name), library: library)
        bedLifts = files.bedTails?.lifts ?? [:]
        actions = Dictionary(bound.compactMap { clip in clip.action.map { ($0, clip) } }) { first, _ in first }
        walkCycle = bound.first { $0.speed != nil && $0.from == Self.walk }
        runCycle = bound.first { $0.speed != nil && $0.from == Self.run }
        bendPose = bound.first { $0.bend != nil }.flatMap { clip in
            guard let rate = clip.bend, let frame = clip.frames.first else { return nil }
            let bent = frame.bones.indices.compactMap { i in
                abs(frame.bones[i].q.real) < 1 - 1e-6 ? (i, frame.bones[i].q) : nil
            }
            return bent.isEmpty ? nil : (bent, rate)
        }
        let root = role("hips") ?? 0
        turnClips = bound.compactMap { clip in
            guard let angle = clip.turn, angle != 0, clip.from == Self.stand, clip.to == Self.stand else { return nil }
            return (clip, angle, Self.pivot(of: clip, root: root, head: rig.bones[root].head))
        }
        // Without a sitting pose she would sit in the rig's rest stance, standing, in the seated splat's place.
        guard let sitting = library.pose(Self.home) else { throw Failure.noClips(Self.home) }
        shown = Self.home
        player = ClipPlayer(sitting)
    }

    /// How far round `pose` has carried her on the floor: the yaw of the root bone, which carries every other, and
    /// where it took the root bone's head, resting at `head`.
    private static func carried(_ pose: SkeletonPose, root: Int, head: SIMD3<Float>) -> (yaw: Float, at: SIMD2<Float>) {
        let world = pose.bones[root].pose(about: head).under(pose.root)
        let q = world.q.real < 0 ? -world.q.vector : world.q.vector
        let at = world.apply(head)
        return (2 * atan2(q.y, q.w), SIMD2(at.x, at.z))
    }

    /// The floor point a turn clip comes round about: where its end leaves her the same, turned.
    private static func pivot(of clip: BoundClip, root: Int, head: SIMD3<Float>) -> SIMD2<Float> {
        guard let last = clip.frames.last else { return .zero }
        let end = carried(last, root: root, head: head)
        // Solves (I - R) p = at - R head for the point p a turn by `yaw` leaves where it was.
        let (c, s) = (cos(end.yaw), sin(end.yaw))
        let rest = SIMD2(head.x, head.z)
        let shift = end.at - SIMD2(c * rest.x + s * rest.y, -s * rest.x + c * rest.y)
        let det = (1 - c) * (1 - c) + s * s
        guard det > 1e-6 else { return rest }
        return SIMD2(((1 - c) * shift.x + s * shift.y) / det, (-s * shift.x + (1 - c) * shift.y) / det)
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
        turning = nil
        lowered = false
        player = ClipPlayer(held)
        shown = pose
    }

    /// Whether clips take her between sitting and standing, so the standing splat can take over from her and hand
    /// back on a frame where both stand alike.
    var stands: Bool { canGo(to: Self.stand, from: Self.home) && canGo(to: Self.home, from: Self.stand) }

    /// Whether she walks on this body: a walk loop to travel by, and clips up to standing and back down.
    var walks: Bool { walkCycle != nil && stands }

    /// What she does standing that the standing splat does where this body has no clip for it.
    static let standingMoves: [String] = [CatAction.jumpUp, .jumpDown, .stretch, .pounce].map(\.rawValue) + ["pat", "bow"]

    /// Whether she needs no standing splat at all: she walks on this body and has a clip for every standing move.
    var standsAlone: Bool { walks && Self.standingMoves.allSatisfy { base(of: $0) == Self.stand } }

    /// Model units per second the walk loop was made for, when she walks on this body.
    var walkSpeed: Float? { walks ? walkCycle?.speed : nil }

    /// Whether a clip or a blend is under way; her breathing loop in her loaf and her weight shifting standing still
    /// don't count, being her rest.
    var isPlaying: Bool { player.isPlaying && !isIdling }

    /// Whether she stands, or a clip takes her up to standing or down from it: her paws carry her, not her seat.
    var isOnFeet: Bool {
        if shown == Self.stand { return true }
        guard let segment = player.segment else { return false }
        return segment.start == Self.stand || segment.end == Self.stand
    }

    /// Seconds until the clips under way have brought her into `shown`, 0 once there.
    var remaining: Float { player.remaining }

    /// Whether she rests in her loaf by its breathing loop; off while another body holds her loaf.
    var breathesInLoaf = true

    /// The clip she breathes by, over and over, while she rests in her loaf.
    static let loafLoop = CatAction.loaf.rawValue
    /// Down from the sphinx her loaf pose is into the low loaf her breathing loop lies in, and back up before she
    /// leaves it.
    static let loafIn = "loafIn"
    static let loafOut = "loafOut"

    /// The clip she shifts her weight by, over and over, while she stands still.
    static let standLoop = "standIdle"

    private var isBreathing: Bool {
        guard let action = player.segment?.clip.action else { return false }
        return action == Self.loafLoop || action == Self.loafIn
    }

    /// Whether a loop she rests in is under way: her breathing in her loaf, or her weight shifting standing still.
    private var isIdling: Bool { isBreathing || player.segment?.clip.action == Self.standLoop }

    /// Whether she lies in the low loaf, down from the sphinx by `loafIn`, so leaving takes `loafOut` first.
    private var lowered = false

    /// Seconds she takes to settle into a breathing loop that starts away from the sphinx, and out of it, where there
    /// are no clips down into it and back.
    static let loafSettle: Float = 0.8

    /// Whether any of the walk loop still shows over her standing pose.
    var isWalking: Bool { walkWeight > 0 }

    /// Her tail over each bed's rim by rest pose (`BedTails`): each tail bone, its rotation on the rim, and the turn to
    /// it from the pose's own rotation.
    private let bedTails: [String: [String: [LaidBone]]]
    /// Per bed and pose, how far her body lifts there (`BedTails.lifts`).
    private let bedLifts: [String: [String: Float]]

    private struct LaidBone {
        let bone: Int
        let onRing: simd_quatf
        let turn: simd_quatf
    }
    /// The bed she rests in (its catalogue id), as the walker places her; nil elsewhere.
    var inBed: String? {
        didSet { if let inBed { lastBed = inBed } }
    }
    /// The bed she was last in, whose tail eases out after she leaves it.
    private var lastBed: String?
    /// How much of her tail on the rim shows: all of it in a bed, eased in and out as she comes and goes.
    private var bedTailShare: Float = 0
    /// Seconds her tail takes to come up onto the ring, and to go back to the clip's.
    static let bedTailTime: Float = 0.35

    private func advanceBedTail(_ dt: Float) {
        let goal: Float = inBed != nil ? 1 : 0
        let step = dt / Self.bedTailTime
        bedTailShare = goal > bedTailShare ? min(bedTailShare + step, goal) : max(bedTailShare - step, goal)
    }

    /// `tails` by bed and bone index; a pose the clips don't reach, rotations that don't match the bones, or a bone
    /// the rig lacks, is left out.
    private static func bedTails(
        _ tails: BedTails?, bones: [String], library: ClipLibrary
    ) -> [String: [String: [LaidBone]]] {
        guard let tails else { return [:] }
        let indices = tails.bones.map { bones.firstIndex(of: $0) }
        return tails.beds.mapValues { poses in laid(poses, indices: indices, library: library) }
    }

    private static func laid(
        _ poses: [String: [SIMD4<Float>]], indices: [Int?], library: ClipLibrary
    ) -> [String: [LaidBone]] {
        var out: [String: [LaidBone]] = [:]
        for (pose, rotations) in poses {
            // A way between two poses ("sit>loaf") has no pose of its own to turn from: only its rotations count.
            let own = pose.contains(Self.wayMark) ? SkeletonPose(bones: indices.count) : library.pose(pose)
            guard rotations.count == indices.count, let own else { continue }
            var laid: [LaidBone] = []
            for (index, rotation) in zip(indices, rotations) {
                guard let index else { break }
                let onRing = simd_normalize(simd_quatf(vector: rotation))
                let from = index < own.bones.count ? own.bones[index].q : Self.noTurn
                laid.append(LaidBone(bone: index, onRing: onRing, turn: simd_normalize(onRing * from.inverse)))
            }
            if laid.count == indices.count { out[pose] = laid }
        }
        return out
    }

    /// `pose` with her tail laid on the rim of `lastBed` by `bedTailShare`. Resting, each tail bone takes its
    /// pose's rotation on the rim. On a way between two poses that both have one, it goes from the one to the other
    /// as the clip plays, by the way's own middle where there is one, the clip's own tail left out: laid over a tail
    /// mid-swing, a pose's turn could point it into the rim. On a way to or from a pose without one (standing), that
    /// pose's turn comes in or goes as the clip plays.
    private func layTail(_ pose: SkeletonPose) -> SkeletonPose {
        guard bedTailShare > 0, let bed = lastBed, let bedTails = bedTails[bed] else { return pose }
        let inside = bedTailShare * bedTailShare * (3 - 2 * bedTailShare)
        let lifts = bedLifts[bed] ?? [:]
        var laid = pose
        func lift(_ metres: Float) { laid.root.t.y += metres * inside }
        func lay(_ bone: Int, toward target: simd_quatf, by share: Float) {
            guard bone < laid.bones.count, share > 0 else { return }
            let turn = simd_normalize(target * laid.bones[bone].q.inverse)
            laid.bones[bone].q = simd_slerp(Self.noTurn, turn, share) * laid.bones[bone].q
        }
        guard let segment = player.segment, segment.clip.action == nil, let progress = player.progress else {
            for bone in bedTails[shown] ?? [] { lay(bone.bone, toward: bone.onRing, by: inside) }
            lift(lifts[shown] ?? 0)
            return laid
        }
        let u = progress * progress * (3 - 2 * progress)
        switch (bedTails[segment.start], bedTails[segment.end]) {
        case let (from?, to?):
            // By the way's own keys where it has them, laid along the clip: straight from one rim to the other the
            // tail passes through it.
            let way = segment.start + String(Self.wayMark) + segment.end
            var keys: [[LaidBone]] = []
            while let key = bedTails["\(way)#\(keys.count + 1)"] { keys.append(key) }
            let path = [from] + keys + [to]
            let heights = [lifts[segment.start] ?? 0] + keys.indices.map { lifts["\(way)#\($0 + 1)"] ?? 0 }
                + [lifts[segment.end] ?? 0]
            let spans = Float(path.count - 1)
            let span = min(Int(progress * spans), path.count - 2)
            let w = keys.isEmpty ? u : progress * spans - Float(span)
            for k in from.indices {
                let target = simd_slerp(path[span][k].onRing, path[span + 1][k].onRing, w)
                lay(from[k].bone, toward: target, by: inside)
            }
            lift(heights[span] + (heights[span + 1] - heights[span]) * w)
        case let (from?, nil):
            for bone in from { lay(bone.bone, toward: bone.turn * laid.bones[bone.bone].q, by: (1 - u) * inside) }
            lift((lifts[segment.start] ?? 0) * (1 - u))
        case let (nil, to?):
            for bone in to { lay(bone.bone, toward: bone.turn * laid.bones[bone.bone].q, by: u * inside) }
            lift((lifts[segment.end] ?? 0) * u)
        case (nil, nil):
            break
        }
        return laid
    }

    private static let noTurn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    /// Joins the two poses of a way in `BedTails` ("sit>loaf").
    private static let wayMark: Character = ">"

    /// Seconds she takes to straighten from her relaxed stand into the rig's rest, and to relax out of it.
    static let squareTime: Float = 0.3
    /// Whether she straightens into the rig's rest, the standing splat's stance: the two bodies line up only there,
    /// so a cut from one to the other waits for it.
    var squaresUp = false
    /// 0 her own pose, 1 the rig's rest.
    private var squareness: Float = 0
    /// Whether she stands all the way in the rig's rest.
    var isSquare: Bool { squareness == 1 }

    /// Back from the standing splat she starts in its stance, the rig's rest, and relaxes out of it.
    func arriveSquare() {
        squareness = 1
        squaresUp = false
    }

    /// Her own pose again at once, for a cut that places her anew.
    func relax() {
        squareness = 0
        squaresUp = false
    }

    private func advanceSquare(_ dt: Float) {
        let step = dt / Self.squareTime
        squareness = squaresUp ? min(squareness + step, 1) : max(squareness - step, 0)
    }

    /// The pose `action` starts from, where she has a clip for it and clips lead there from sitting.
    func base(of action: String) -> String? {
        guard let clip = actions[action], canGo(to: clip.from, from: Self.home) else { return nil }
        return clip.from
    }

    /// Resting in her loaf she breathes by its loop, each time it ends again: from the sphinx she first settles down
    /// into the low loaf the loop lies in, where she has the clip for that.
    private func breatheInLoaf() {
        guard breathesInLoaf, !player.isPlaying, turning == nil, walkWeight == 0, let loop = actions[Self.loafLoop] else {
            return
        }
        let breath = ClipSegment(clip: loop, reversed: false)
        if lowered { return player.play([breath]) }
        if let settle = actions[Self.loafIn], settle.from == shown, settle.to == loop.from {
            lowered = true
            return player.play([ClipSegment(clip: settle, reversed: false), breath])
        }
        guard shown == loop.from else { return }
        player.play([breath], blend: Self.loafSettle)
    }

    /// Standing still she shifts her weight by its loop, each time it ends again; walking or turning, the loop rests.
    private func shiftWeight() {
        guard shown == Self.stand, !player.isPlaying, turning == nil, walkWeight == 0,
              let loop = actions[Self.standLoop], loop.from == Self.stand else { return }
        player.play([ClipSegment(clip: loop, reversed: false)])
    }

    /// The way up out of the low loaf to the sphinx, when she lies in it.
    private var risingFromLoaf: ClipSegment? {
        guard lowered, let rise = actions[Self.loafOut] else { return nil }
        return ClipSegment(clip: rise, reversed: false)
    }

    /// Seconds `action`'s own clip lasts, without the way to its base pose.
    func length(of action: String) -> Float? { actions[action]?.duration }

    /// Plays `action`, by the fewest clips to its base pose first, and ends where it ends.
    func perform(_ action: String) {
        guard let clip = actions[action], let route = library.route(from: shown, to: clip.from) else { return }
        endTurn()
        player.play(route + [ClipSegment(clip: clip, reversed: false)])
        shown = clip.to
    }

    /// Whether an action clip is under way, the loops she rests in aside.
    var isActing: Bool { player.segment?.clip.action != nil && !isIdling }

    /// Whether she is turning on the spot by a clip.
    var isTurning: Bool { turning != nil }

    /// Whether she can turn on the spot by `angle` radians (positive to her left) with a clip: standing still, and
    /// the turn large enough that stepping round would show.
    func canTurn(by angle: Float) -> Bool {
        abs(angle) >= Self.leastClipTurn && shown == Self.stand && !isPlaying && turning == nil
            && turnClips.contains { ($0.angle > 0) == (angle > 0) }
    }

    /// Starts a turn on the spot by `angle` radians with the clip turning her that way, its turning scaled to the
    /// angle; the caller moves her by `advanceTurn` as it plays. Returns its seconds, nil without a clip that way.
    func startTurn(by angle: Float) -> Float? {
        guard let turn = turnClips.first(where: { ($0.angle > 0) == (angle > 0) }) else { return nil }
        turning = Turning(clip: turn.clip, pivot: turn.pivot, scale: angle / turn.angle)
        return turn.clip.duration
    }

    /// Advances the turn under way by `dt` and says how far it has brought her round: the yaw and the motion of model
    /// space to set her by, from where she stood, and whether it is over. Nil with no turn under way.
    func advanceTurn(_ dt: Float) -> (yaw: Float, motion: Pose, done: Bool)? {
        guard var turn = turning else { return nil }
        turn.time = min(turn.time + dt, turn.clip.duration)
        let done = turn.time >= turn.clip.duration
        turning = done ? nil : turn
        let root = hips ?? 0
        let yaw = turn.scale * Self.carried(turn.clip.sample(turn.time), root: root, head: heads[root]).yaw
        return (yaw, Self.turnMotion(yaw, about: turn.pivot), done)
    }

    /// Ends the turn under way where it is, the pose it showed held, for what comes next to blend from.
    private func endTurn() {
        guard let turn = turning else { return }
        turning = nil
        player = ClipPlayer(turnPose(turn))
    }

    /// The turn clip's pose less how far it has carried her round, which the walker has set her by.
    private func turnPose(_ turn: Turning) -> SkeletonPose {
        var pose = turn.clip.sample(turn.time)
        let root = hips ?? 0
        let yaw = Self.carried(pose, root: root, head: heads[root]).yaw
        pose.root = pose.root.under(Self.turnMotion(yaw, about: turn.pivot).inverse)
        return pose
    }

    private static func turnMotion(_ yaw: Float, about pivot: SIMD2<Float>) -> Pose {
        Pose.about(SIMD3(pivot.x, 0, pivot.y), .y(yaw))
    }

    /// Sets off for `pose` by the fewest clips; without a way there it eases into the pose where a clip holds it, and
    /// otherwise stays as it is. Changing course mid-clip, it turns back along the clip or finishes it, whichever
    /// reaches `pose` by fewer clips, so it never jumps.
    func go(to pose: String) {
        endTurn()
        guard pose != shown else { return }
        // A move or her breathing is left at once for the pose; only a way between poses is turned back or finished.
        if let segment = player.segment, segment.clip.action == nil {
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
        if let rise = risingFromLoaf, let route = library.route(from: rise.end, to: pose) {
            lowered = false
            player.play([rise] + route)
            shown = pose
            return
        }
        let blend = isBreathing ? Self.loafSettle : ClipPlayer.blendTime
        if let straight = actions.values.first(where: { $0.from == shown && $0.to == pose && $0.from != $0.to }) {
            player.play([ClipSegment(clip: straight, reversed: false)], blend: blend)
        } else if let route = library.route(from: shown, to: pose) {
            player.play(route, blend: blend)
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
        breatheInLoaf()
        shiftWeight()
        advanceWalk(dt, stride: stride)
        advanceBend(dt, turn: turn)
        advanceSquare(dt)
        advanceBedTail(dt)
        looking += ((isActing ? 0 : 1) - looking) * min(dt / Self.lookHandover, 1)
        guard skinning else { return }
        var pose = player.current
        if let turning { pose = turnPose(turning) }
        if let walkCycle, walkWeight > 0 {
            let u = walkWeight * walkWeight * (3 - 2 * walkWeight)
            var gait = walkCycle.sampleLoop(walkTime)
            if let runCycle, runShare > 0 { gait = gait.mix(runCycle.sampleLoop(runTime), runShare) }
            pose = pose.mix(gait, u)
        }
        if squareness > 0 {
            let u = squareness * squareness * (3 - 2 * squareness)
            pose = pose.mix(SkeletonPose(bones: pose.bones.count), u)
        }
        pose = layTail(pose)
        var local = pose.bones.indices.map { pose.bones[$0].pose(about: heads[$0]) }
        func over(_ bone: Int?, _ turn: simd_quatf, about pivot: SIMD3<Float>? = nil) {
            guard let bone else { return }
            local[bone] = Pose.about(pivot ?? heads[bone], turn).under(local[bone])
        }
        if let bendPose, bend != 0 {
            for (bone, q) in bendPose.bones {
                // Bent right is bent left mirrored: the turn about y and the roll about z change sign.
                let side = bend > 0 ? q : simd_quatf(ix: q.imag.x, iy: -q.imag.y, iz: -q.imag.z, r: q.real)
                over(bone, simd_slerp(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), side, abs(bend)))
            }
        }
        let turning = still * looking
        over(head, .y(look.headYaw * turning) * .x(look.headPitch * turning) * .z(look.headRoll * turning))
        over(earLeft, .y(-look.earTurnLeft) * .x(-look.earsBack) * .z(-look.earLeft))
        over(earRight, .y(look.earTurnRight) * .x(-look.earsBack) * .z(look.earRight))
        for (lid, shut) in zip(lids, [look.lidLeft, look.lidRight]) {
            guard let lid else { continue }
            over(lid.upper, .x(-CatRig.lidSwing.upper * shut))
            over(lid.lower, .x(CatRig.lidSwing.lower * shut), about: heads[lid.upper])
        }
        // Laid over a bed's rim, her tail stays there: only its tip still flicks.
        let laid = bedTailShare * bedTailShare * (3 - 2 * bedTailShare)
        for (i, bone) in tail.enumerated() where i < look.tail.count {
            let j = look.tail[i]
            let moving = looking * (i == tail.count - 1 ? 1 : 1 - laid)
            over(bone, .y(j.sway * moving) * .x(-j.lift * moving) * .z(j.lean * moving))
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
        bones = world
        let weights = correctives?.weights { name in boneNames.firstIndex(of: name).map { pose.bones[$0].q } } ?? []
        skinner?.run(world.map(DualQuat.init), correctives: weights, paced: paced)
        mesh?.update(world)
    }

    private func advanceWalk(_ dt: Float, stride: Float?) {
        guard let walkCycle, let speed = walkCycle.speed else { return }
        let step = dt / Self.walkBlend
        walkWeight = stride == nil ? max(walkWeight - step, 0) : min(walkWeight + step, 1)
        if let stride { walkTime = (walkTime + stride / speed).truncatingRemainder(dividingBy: walkCycle.period) }
        advanceRun(dt, stride: stride, walking: speed)
        // Setting off again she starts the loop from its first frame, near her standing pose.
        if walkWeight == 0 {
            walkTime = 0
            runTime = 0
        }
    }

    /// The gallop comes in from half again her walking speed and has taken over by its own, each loop moved on by how
    /// far she goes.
    private func advanceRun(_ dt: Float, stride: Float?, walking: Float) {
        guard let runCycle, let running = runCycle.speed, running > walking, dt > 0 else { return }
        let pace = (stride ?? 0) / dt
        let from = 1.5 * walking
        let u = min(max((pace - from) / max(running - from, 1e-3), 0), 1)
        let goal = stride == nil ? 0 : u * u * (3 - 2 * u)
        runShare += (goal - runShare) * min(dt / Self.walkBlend, 1)
        if let stride { runTime = (runTime + stride / running).truncatingRemainder(dividingBy: runCycle.period) }
    }

    private func advanceBend(_ dt: Float, turn: Float) {
        guard let rate = bendPose?.rate else { return }
        let u = walkWeight * walkWeight * (3 - 2 * walkWeight)
        let goal = u * min(max(turn / rate, -1), 1)
        bend += (goal - bend) * min(dt / Self.bendLag, 1)
        if abs(bend) < 1e-4, goal == 0 { bend = 0 }
    }

    /// Draws it with `model`, a skinned mesh whose joints carry this rig's bone names (`CatMeshRig`), from now on.
    func wear(_ model: Entity) throws {
        mesh = try CatMeshRig(model, bones: boneNames)
        entity = model
    }
}
