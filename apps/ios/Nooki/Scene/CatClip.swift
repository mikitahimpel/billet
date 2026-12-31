import Foundation
import simd

/// A skeletal clip for a one-body cat (`CatOneBody`), as `<body>.<from>_to_<to>.clip.json`:
///
///     { "fps": 30, "from": "sit", "to": "loaf",
///       "bones": ["hips", "chest", ...],
///       "frames": [{ "root": [x, y, z], "rootRotation": [x, y, z, w],
///                    "rotations": [[x, y, z, w], ...], "translations": [[x, y, z], ...] }] }
///
/// Model space: meters, +Y up, front -Z, bones resting unrotated at their `.rig.json` heads. A bone's rotation turns it
/// about its own head relative to its parent: posed, `world = parentWorld ∘ translate(t) ∘ rotate(q about head)`. Bones
/// without a parent hang from the root, a rigid motion of the whole model (`rootRotation` about the origin, then
/// `root`). `rootRotation` and `translations` may be left out; bones the clip does not list rest. `from` and `to` name
/// rest poses (`NookiRestPose` raw values, or `stand`); without them the file name says them.
///
/// A clip with `"loop": true` is played in place over and over while she travels, frame 0 following the last, at
/// `speed` (m/s) forward: `<body>.<name>.clip.json`, named by its file and taking her between no poses.
///
/// A clip with a `turn` (degrees, positive to her left, about +Y) turns her on the spot from standing to standing,
/// its root bone and `root` carrying her round. A one-frame clip with a `bend` is a pose laid over the walk: the
/// clip's bones bent as when she turns left at `bend` rad/s.
///
/// A clip with an `action` (a `CatAction` raw value) is that move, played from its `from` pose (the action's base) to
/// its `to` (where it ends); it is no way between poses.
nonisolated struct CatClip: Decodable {
    nonisolated struct Frame: Decodable {
        let root: SIMD3<Float>?
        let rootRotation: SIMD4<Float>?
        let rotations: [SIMD4<Float>]
        let translations: [SIMD3<Float>]?
    }

    let fps: Float
    var from: String?
    var to: String?
    let bones: [String]
    let frames: [Frame]
    let loop: Bool?
    let speed: Float?
    let turn: Float?
    let bend: Float?
    let action: String?

    nonisolated enum Failure: Error {
        case malformed(String)
    }

    /// Every clip of `body` in `bundle`, named from the file where the file does not say.
    static func all(of body: String, in bundle: Bundle) throws -> [CatClip] {
        let prefix = "\(body)."
        let suffix = ".clip.json"
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        return try urls.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.lastPathComponent.hasSuffix(suffix) }
            .map { url in
                var clip = try JSONDecoder().decode(CatClip.self, from: Data(contentsOf: url))
                let name = url.lastPathComponent.dropFirst(prefix.count).dropLast(suffix.count)
                let ends = name.components(separatedBy: "_to_")
                if clip.loop == true || clip.bend != nil, ends.count == 1 {
                    clip.from = String(name)
                    clip.to = String(name)
                }
                if clip.from == nil, ends.count == 2 { clip.from = ends[0] }
                if clip.to == nil, ends.count == 2 { clip.to = ends[1] }
                guard clip.from != nil, clip.to != nil else { throw Failure.malformed(url.lastPathComponent) }
                return clip
            }
    }
}

/// One bone's part of a pose, relative to its parent: a turn about its rest head, then a shift.
nonisolated struct BonePose {
    var q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    var t = SIMD3<Float>.zero

    func mix(_ other: BonePose, _ u: Float) -> BonePose {
        BonePose(q: simd_slerp(q, other.q, u), t: simd_mix(t, other.t, SIMD3(repeating: u)))
    }

    /// As a motion of model space, for a bone resting at `head`.
    func pose(about head: SIMD3<Float>) -> Pose {
        var pose = Pose.about(head, q)
        pose.t += t
        return pose
    }
}

/// A whole skeleton's pose: the root's motion and each bone's part, in the rig's bone order.
nonisolated struct SkeletonPose {
    var root = Pose()
    var bones: [BonePose]

    init(bones count: Int) {
        bones = Array(repeating: BonePose(), count: count)
    }

    func mix(_ other: SkeletonPose, _ u: Float) -> SkeletonPose {
        var out = self
        out.root = root.mix(other.root, u)
        for i in bones.indices { out.bones[i] = bones[i].mix(other.bones[i], u) }
        return out
    }

    /// Whether `other` is this pose to within what shows: every bone turned alike to `matchAngle` radians and
    /// shifted alike to `matchShift` model units.
    func matches(_ other: SkeletonPose) -> Bool {
        func close(_ a: (simd_quatf, SIMD3<Float>), _ b: (simd_quatf, SIMD3<Float>)) -> Bool {
            let turnedAlike = abs(simd_dot(a.0.vector, b.0.vector)) > cos(Self.matchAngle / 2)
            return turnedAlike && simd_distance(a.1, b.1) < Self.matchShift
        }
        let bonesClose = zip(bones, other.bones).allSatisfy { a, b in close((a.q, a.t), (b.q, b.t)) }
        return bonesClose && close((root.q, root.t), (other.root.q, other.root.t))
    }

    static let matchAngle: Float = 0.01
    static let matchShift: Float = 0.001
}

/// A clip bound to one rig: its frames as `SkeletonPose`s in the rig's bone order.
nonisolated struct BoundClip {
    let from: String
    let to: String
    let fps: Float
    let frames: [SkeletonPose]
    /// Model units forward per second of a loop; nil for a clip between poses.
    let speed: Float?
    /// Radians a turn on the spot comes round by, positive to her left.
    let turn: Float?
    /// Radians a second of turning the bend pose is bent at.
    let bend: Float?
    /// The `CatAction` this clip plays, from its base pose `from` to `to`.
    let action: String?

    var duration: Float { Float(max(frames.count - 1, 0)) / fps }

    /// A loop's length, from frame 0 round to frame 0 again.
    var period: Float { Float(frames.count) / fps }

    /// Bones the rig lacks are a mismatch; bones the clip lacks rest.
    init(_ clip: CatClip, bones: [String]) throws {
        guard let from = clip.from, let to = clip.to, clip.fps > 0, !clip.frames.isEmpty else {
            throw CatClip.Failure.malformed("\(clip.from ?? "?")_to_\(clip.to ?? "?")")
        }
        let indices = try clip.bones.map { name in
            guard let index = bones.firstIndex(of: name) else { throw CatClip.Failure.malformed(name) }
            return index
        }
        self.from = from
        self.to = to
        fps = clip.fps
        if clip.loop == true {
            guard let speed = clip.speed, speed > 0 else { throw CatClip.Failure.malformed("\(from) speed") }
            self.speed = speed
        } else {
            speed = nil
        }
        turn = clip.turn.map { $0 * .pi / 180 }
        if let bend = clip.bend, !(bend > 0) { throw CatClip.Failure.malformed("\(from) bend") }
        self.bend = clip.bend
        action = clip.action
        frames = try clip.frames.map { frame in
            guard frame.rotations.count == indices.count,
                  frame.translations.map({ $0.count == indices.count }) ?? true
            else { throw CatClip.Failure.malformed("\(from)_to_\(to) frame") }
            var pose = SkeletonPose(bones: bones.count)
            let turn = frame.rootRotation.map { simd_normalize(simd_quatf(vector: $0)) } ?? pose.root.q
            pose.root = Pose(q: turn, t: frame.root ?? .zero)
            for (k, index) in indices.enumerated() {
                pose.bones[index].q = simd_normalize(simd_quatf(vector: frame.rotations[k]))
                pose.bones[index].t = frame.translations?[k] ?? .zero
            }
            return pose
        }
    }

    /// The pose `time` seconds in, held at either end.
    func sample(_ time: Float) -> SkeletonPose {
        let position = min(max(time * fps, 0), Float(frames.count - 1))
        let index = Int(position)
        guard index + 1 < frames.count else { return frames[frames.count - 1] }
        return frames[index].mix(frames[index + 1], position - Float(index))
    }

    /// A loop's pose `time` seconds in, round and round.
    func sampleLoop(_ time: Float) -> SkeletonPose {
        let count = Float(frames.count)
        var position = (time * fps).truncatingRemainder(dividingBy: count)
        if position < 0 { position += count }
        let index = min(Int(position), frames.count - 1)
        return frames[index].mix(frames[(index + 1) % frames.count], position - Float(index))
    }
}

/// One clip played forward, or backward to go from its `to` to its `from`.
nonisolated struct ClipSegment {
    let clip: BoundClip
    let reversed: Bool

    var start: String { reversed ? clip.to : clip.from }
    var end: String { reversed ? clip.from : clip.to }

    func sample(_ time: Float) -> SkeletonPose {
        clip.sample(reversed ? clip.duration - time : time)
    }
}

/// A body's clips as ways between its rest poses.
nonisolated struct ClipLibrary {
    let clips: [BoundClip]

    /// The pose `name` as the clips hold it: where a clip ends in it, else where one starts from it.
    func pose(_ name: String) -> SkeletonPose? {
        if let clip = clips.first(where: { $0.to == name }) { return clip.frames.last }
        return clips.first(where: { $0.from == name })?.frames.first
    }

    /// The fewest clips from `start` to `end` played as they were made; only where none lead there, the fewest with
    /// some played backward, since a move played backward shows its weight shifting the wrong way. Nil without a way.
    func route(from start: String, to end: String) -> [ClipSegment]? {
        guard start != end else { return [] }
        let forward = clips.map { ClipSegment(clip: $0, reversed: false) }
        return route(from: start, to: end, by: forward)
            ?? route(from: start, to: end, by: forward + clips.map { ClipSegment(clip: $0, reversed: true) })
    }

    private func route(from start: String, to end: String, by ways: [ClipSegment]) -> [ClipSegment]? {
        var reached: [String: [ClipSegment]] = [start: []]
        var frontier = [start]
        while !frontier.isEmpty {
            var next: [String] = []
            for at in frontier {
                // Forward ways come first in `ways`, so a pose reached both ways takes the clip as it was made.
                for way in ways where way.start == at && reached[way.end] == nil {
                    reached[way.end] = reached[at]! + [way]
                    next.append(way.end)
                }
            }
            if let found = reached[end] { return found }
            frontier = next
        }
        return nil
    }
}

/// Plays clips on a skeleton, each change of course blended in from wherever the skeleton was.
nonisolated struct ClipPlayer {
    /// Seconds a new clip or a held pose takes to take over from the pose before it.
    static let blendTime: Float = 0.15

    private(set) var current: SkeletonPose
    private var blendFrom: SkeletonPose
    private var blended: Float = blendTime
    /// Seconds the blend under way takes.
    private var blendLength: Float = blendTime
    private var queue: [ClipSegment] = []
    private var time: Float = 0
    private var target: SkeletonPose

    init(_ pose: SkeletonPose) {
        current = pose
        blendFrom = pose
        target = pose
    }

    var isPlaying: Bool { !queue.isEmpty || blended < blendLength }

    /// The segment under way, nil once the last one has ended.
    var segment: ClipSegment? { queue.first }

    /// How far through the segment under way it has played, 0 to 1; nil with none.
    var progress: Float? {
        guard let segment else { return nil }
        return min(time / max(segment.clip.duration, 1e-6), 1)
    }

    /// Seconds until the segments queued and the blend under way are over.
    var remaining: Float {
        let clips = queue.reduce(0) { $0 + $1.clip.duration } - time
        return max(clips, blendLength - blended, 0)
    }

    /// Plays `segments` one after another, then holds the last one's end, blending in over `blend` seconds.
    mutating func play(_ segments: [ClipSegment], blend: Float = blendTime) {
        guard !segments.isEmpty else { return }
        queue = segments
        time = 0
        startBlend(blend)
    }

    /// Plays the segment under way backward from where it is, with no blend since the pose is the same, then `rest`.
    mutating func turnBack(then rest: [ClipSegment]) {
        guard let segment = queue.first else { return play(rest) }
        queue = [ClipSegment(clip: segment.clip, reversed: !segment.reversed)] + rest
        time = max(segment.clip.duration - time, 0)
    }

    /// Finishes the segment under way, then plays `rest` in place of what was queued after it.
    mutating func finish(then rest: [ClipSegment]) {
        guard let segment = queue.first else { return play(rest) }
        queue = [segment] + rest
    }

    /// Eases into `pose` and holds it.
    mutating func hold(_ pose: SkeletonPose) {
        queue = []
        target = pose
        startBlend()
    }

    mutating func advance(_ dt: Float) {
        if let segment = queue.first {
            time += dt
            target = segment.sample(time)
            if time >= segment.clip.duration {
                // A next segment starting where this one ended needs no blend; one made apart from it blends in, as a
                // clip started from a held pose does.
                time -= segment.clip.duration
                queue.removeFirst()
                if let next = queue.first {
                    let ended = segment.sample(segment.clip.duration)
                    if !ended.matches(next.sample(0)) { startBlend() }
                    target = next.sample(time)
                }
            }
        }
        blended = min(blended + dt, blendLength)
        let u = blended / blendLength
        current = blendFrom.mix(target, u * u * (3 - 2 * u))
    }

    private mutating func startBlend(_ length: Float = blendTime) {
        blendFrom = current
        blended = 0
        blendLength = length
    }
}
