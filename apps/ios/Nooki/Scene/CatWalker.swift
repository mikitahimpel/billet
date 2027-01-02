import DecorInterface
import Foundation
import Pet
import RealityKit
import simd

private func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
private func ease(_ t: Float) -> Float { t * t * (3 - 2 * t) }
/// Like `ease`, and with no acceleration at either end.
private func glide(_ t: Float) -> Float { t * t * t * (t * (6 * t - 15) + 10) }
private func shortest(_ a: Float, _ b: Float) -> Float { a + atan2(sin(b - a), cos(b - a)) }
private func facing(_ dx: Float, _ dz: Float) -> Float { atan2(-dx, -dz) }

// Model units the chest and the hips move at a full breath in.
private let breathChest = SIMD3<Float>(0, 0.0014, -0.0005)
private let breathHips = SIMD3<Float>(0, 0.0003, 0)

/// Her breathing, one breath at a time, each a little longer or deeper than the last: about 0.4 a second, slower and
/// deeper when drowsy, quicker and deeper after exertion. `value` is how far in she has breathed, about 0 to 1.
private struct Breath {
    var phase = Float.random(in: 0..<1)
    var value: Float = 0
    var length = Float.random(in: 0.85..<1.2)
    var depth = Float.random(in: 0.75..<1.15)

    /// `drowse` and `effort` run from 0 to 1.
    mutating func update(_ dt: Float, drowse: Float, effort: Float) {
        phase += dt * 0.4 * (1 - 0.35 * drowse) * (1 + 0.7 * effort) / length
        if phase >= 1 {
            phase = phase.truncatingRemainder(dividingBy: 1)
            length = .random(in: 0.85..<1.2)
            depth = .random(in: 0.75..<1.15)
        }
        // In over the first 40% of a breath, out over the next 45%, then a pause.
        let u = phase
        let shape = u < 0.4 ? ease(u / 0.4) : u < 0.85 ? 1 - ease((u - 0.4) / 0.45) : 0
        value = shape * depth * (1 + 0.5 * drowse) * (1 + 0.4 * effort)
    }
}

/// Mochi on her two skeletons, ported from nooki-scene/src/three/catWalker.js and catSeat.js. Sitting she looks around,
/// twitches her ears and waves her tail on the seated splat, and lies down in a loaf to doze when tired; given a route
/// she swaps to the standing one crouched in the seated silhouette, gets up, walks and jumps along its waypoints, and
/// sits down at the other end.
final class CatWalker {
    struct Waypoint {
        enum Move { case walk, jump }
        var at: SIMD3<Float>
        /// How she gets to this point from the one before.
        var move: Move = .walk
    }

    /// Somewhere she can go from her resting spot and sit for a while: `path` leads there from it, each waypoint
    /// reached by its `move`, `rest` is her yaw once there, and `arrive` runs as she lands on the last one.
    struct Destination {
        let id: String
        var path: [Waypoint]
        var rest: Float
        /// A couple of paw pats on whatever she landed on, before she sits.
        var play = false
        /// A sniff at what she came to, on her feet, before she sits.
        var sniff = false
        var arrive: (() -> Void)?
        /// The bed she rests in there (its catalogue id), whose rim her one body lays her tail over.
        var bed: String?
    }

    /// Body postures as rig values; feet are offsets (up, back) from the rest paws in model units, `tail` lifts each
    /// tail joint (negative lowers it).
    struct Posture {
        var lift: Float = 0, back: Float = 0, pitch: Float = 0, bend: Float = 0, headPitch: Float = 0, seat: Float = 0
        var fore = SIMD2<Float>.zero, hind = SIMD2<Float>.zero
        /// Moves the left and the right hind paw back by its own amount on top of `hind`, model units: while she
        /// changes posture they step to their new place one after the other.
        var hindSplit = SIMD2<Float>.zero
        var tail: [Float] = [0, 0, 0]
        /// Swings each tail joint to her left, radians.
        var sway: [Float] = [0, 0, 0]

        static let stand = Posture()

        /// The angle each tail joint turns its bone by: a smooth curve keeps them close, a kink is one far larger.
        var tailBends: [Float] {
            zip(tail, sway).map { lift, sway in
                let (cs, cl) = (cos(sway), cos(lift))
                return acos(min(max((cs + cl + cs * cl - 1) / 2, -1), 1))
            }
        }
        // Rump down with the hind paws drawn in under her, chest up on straight fore legs, tail round her left side:
        // of the standing splat's upright postures the one whose outline lies closest on the seated splat's from the
        // sides, front, back and above (tools/cat-motion, `fit`), both leaning forward by `swapLean`, with the head
        // exactly where the seated splat has it, for the swap between the two.
        static let sit = Posture(lift: -0.0194, back: -0.0288, pitch: 0.75, bend: -0.7, headPitch: 0, seat: 1,
                                 fore: [-0.006, -0.005], hind: [0.02, -0.12], tail: [-0.3, -0.7, -0.3], sway: [0.9, 0.95, 1.1])
        /// Radians both splats lean forward about the floor where one takes over from the other: sitting, a cat
        /// leans over her fore paws before she gets up and comes back upright after she sits down.
        static let swapLean: Float = 0.16
        // Lying with her paws tucked under her and the tail along her side.
        static let loaf = Posture(lift: -0.065, bend: 0.05, headPitch: 0.05, fore: [0, 0.035], hind: [0, -0.03],
                                  tail: [-0.9, -0.7, -0.6], sway: [0.7, 0.6, 0.6])

        /// How much of a behaviour's tail-tip lift plays at this body height: all of it down to a crouch's -0.035,
        /// none in the loaf, whose tail rests on the floor and would fold back up at the tip.
        static func tipLiftShare(lift: Float) -> Float { 1 - smoothstep(-lift, 0.035, 0.065) }

        static func blend(_ a: Posture, _ b: Posture, _ t: Float) -> Posture {
            Posture(lift: lerp(a.lift, b.lift, t), back: lerp(a.back, b.back, t), pitch: lerp(a.pitch, b.pitch, t),
                    bend: lerp(a.bend, b.bend, t), headPitch: lerp(a.headPitch, b.headPitch, t), seat: lerp(a.seat, b.seat, t),
                    fore: simd_mix(a.fore, b.fore, SIMD2(repeating: t)), hind: simd_mix(a.hind, b.hind, SIMD2(repeating: t)),
                    hindSplit: simd_mix(a.hindSplit, b.hindSplit, SIMD2(repeating: t)),
                    tail: zip(a.tail, b.tail).map { lerp($0, $1, t) },
                    sway: zip(a.sway, b.sway).map { lerp($0, $1, t) })
        }

        /// When each part of her moves within a change of posture, as shares of its time: a cat does not morph from
        /// one pose to the next, her parts go in turn and overlap.
        struct Order {
            var pitch, lift, bend, back, head, tail, fore, hindLeft, hindRight: ClosedRange<Float>

            // Up from sitting: the chest and head go forward first, the hind legs push the rump up (most of the push
            // in the first half), the hind paws step back out from under her one after the other, the tail comes up
            // last.
            static let rising = Order(pitch: 0.05...0.7, lift: 0...0.75, bend: 0.08...0.8, back: 0...0.65, head: 0...0.5,
                                      tail: 0.25...1, fore: 0.1...0.6, hindLeft: 0.3...0.62, hindRight: 0.56...0.9)
            // Down to sitting: the hind paws step in under her, the rump goes down onto them, the chest comes up, the
            // head settles and the tail comes round last.
            static let sitting = Order(pitch: 0.2...0.85, lift: 0.15...0.9, bend: 0.25...0.95, back: 0.1...0.75,
                                       head: 0.35...0.9, tail: 0.4...1, fore: 0.3...0.7, hindLeft: 0...0.3,
                                       hindRight: 0.22...0.52)

            func share(_ range: ClosedRange<Float>, _ u: Float) -> Float {
                min(max((u - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            }
        }

        /// `u` of the way from `a` to `b` in time, each part as far as `order` has it by then.
        static func blend(_ a: Posture, _ b: Posture, _ u: Float, _ order: Order) -> Posture {
            guard u < 1 else { return b }
            func at(_ range: ClosedRange<Float>) -> Float { glide(order.share(range, u)) }
            let (tail, head, fore) = (at(order.tail), at(order.head), at(order.fore))
            let reach = b.hind.y + b.hindSplit - a.hind.y - a.hindSplit
            return Posture(lift: lerp(a.lift, b.lift, at(order.lift)), back: lerp(a.back, b.back, at(order.back)),
                           pitch: lerp(a.pitch, b.pitch, at(order.pitch)), bend: lerp(a.bend, b.bend, at(order.bend)),
                           headPitch: lerp(a.headPitch, b.headPitch, head), seat: lerp(a.seat, b.seat, head),
                           fore: simd_mix(a.fore, b.fore, SIMD2(repeating: fore)),
                           hind: [lerp(a.hind.x, b.hind.x, at(order.lift)), a.hind.y],
                           hindSplit: a.hindSplit + reach * SIMD2(at(order.hindLeft), at(order.hindRight)),
                           tail: zip(a.tail, b.tail).map { lerp($0, $1, tail) },
                           sway: zip(a.sway, b.sway).map { lerp($0, $1, tail) })
        }
    }

    /// A change of posture under way. It runs beside the steps, so the next one may start before she is all the way
    /// there.
    private struct Change {
        let from, to: Posture
        let order: Posture.Order
        let duration: Float
        var time: Float = 0
    }

    // Model units a hind paw clears the floor by as it steps to its new place under her.
    private static let pawStep: Float = 0.007
    // How far she squashes down into a swap of her splats, as a share of her height; the body that takes over comes
    // back up from it, so the cut falls inside one move.
    private static let swapSquash: Float = 0.035

    private struct Step {
        let duration: Float
        let run: (_ u: Float) -> Void
        var time: Float = 0
        /// A step with no set length: called with the frame's seconds until it says it is done.
        var open: ((_ dt: Float) -> Bool)?
        /// Where a walk along the floor is headed, for the step before it to round the corner into it.
        var target: SIMD3<Float>?
        /// Part of a chase, dropped when what she chases moves.
        var chase = false
    }

    // Room units from a corner of her path where she starts to turn into the next leg, less than the margin her
    // routes keep from the furniture (Occupancy.clearance).
    private static let cornerCut: Float = 0.03

    /// How quickly she gets about; a game sets her eager pace and gives her usual one back after. Walking on her one
    /// body, her usual pace goes at its walk loop's own speed, where the loop steps as a real cat does; other paces
    /// keep their ratio to it.
    var pace: CatPace {
        get { chosenPace.walking(times: walkFactor) }
        set { chosenPace = newValue }
    }
    private var chosenPace = CatPace.usual
    private let walkFactor: Float
    // Seconds the head takes to follow the body's bob, pitch and roll while walking.
    private let headLag: Float = 0.3

    let behavior: CatBehavior
    /// Plans a trip on her own every now and then; off, she waits for `trip()`.
    var wandering: Bool
    /// Set when a brain sends her about and says when she rests: she neither wanders, comes home nor lies down on
    /// her own.
    var directed = false {
        didSet { behavior.directed = directed }
    }
    /// Her lying splats, the loaf and the curled sleep, cut to in one frame from sitting. Without one she lies down
    /// in her loaf on the standing splat instead, and asks for it (`needsBody`); one that comes takes over.
    private(set) var bodies: [NookiRestPose: CatRig]
    var needsBody: ((NookiRestPose) -> Void)?
    /// The body the brain has her rest in; `sit` whenever she is on the move.
    private(set) var rest = NookiRestPose.sit
    /// Seconds since the last cut between rest bodies, for the settle squash.
    private var settleTime: Float = 10
    /// The standing skeleton, posed every frame whichever splat shows.
    let standing: CatRig
    let seated: CatRig
    /// With Labs → One-body Mochi, the one body she rests in, changing pose by its clips: it stands in for the seated
    /// splat and the lying ones, but for a rest pose it has no clip to, where its lying splat draws her as without it.
    let one: CatOneBody?
    /// Whether the seated splat and the lying ones draw her while her one body holds sitting, her loaf or her sleep.
    let holdsOnBodies: Bool
    /// The pose a splat holds her in, and how opaque it is over her one body (1 alone, 0 gone).
    private var hold: (pose: String, share: Float)?
    /// Seconds a splat takes to fade in over her one body, in the last of the clips bringing her into its pose (where
    /// her one body is close to it, and still shows its seams), and out again at the start of the next clip. Her
    /// curl's splat comes in from earlier, as she gets low in it, since her one body's ball is never to be seen bare.
    private static func holdFade(_ pose: String) -> Float { pose == NookiRestPose.sleep.rawValue ? 0.8 : 0.4 }

    private let group: Entity
    private let scale: Float
    private let gait: Gait
    private let tailSpring: TailSpring
    /// Where she rests between outings, facing `homeYaw`.
    private var home: SIMD3<Float>
    private var homeYaw: Float
    /// The route's far end, where `trip()` takes her.
    private(set) var main: Destination?
    /// Where she is sitting now, nil at home.
    private var away: Destination?
    private var yaw: Float
    /// Her extra turn about her spot while she sleeps (radians, set by the room): a room's rest yaw suits her sitting,
    /// but curled asleep she may lie across a narrow seat. She turns as she lies down and back as she gets up.
    var sleepTurn: Float = 0
    private var sleepTurned = Glide(value: 0)
    /// How fast she turns by `sleepTurn` (1/s): most of the way over her loaf-to-sleep clip, 2.2 s.
    private static let sleepTurnRate: Float = 2.5
    private var planYaw: Float = 0
    private var steps: [Step] = []
    private var wait: Float
    private var time: Float = 0
    private var posture = Posture.sit
    private var rested = Glide(value: 1)
    private var resting: Float { min(max(rested.value, 0), 1) }
    private var lookPitch = Glide(value: 0)
    private var gaze: Float = 0
    /// How far the head turns ahead of the body round a turn, and how far it has got.
    private var lead: Float = 0
    private var lookYaw = Glide(value: 0)
    private var stepping = false
    /// Set by a step in which she has not stirred yet: she still rests as she was.
    private var lingering = false
    /// On her feet on her one body, walking by its loop, in place of the standing splat.
    private var oneOnFoot = false
    /// Whether the steps queued so far leave her standing on her one body; what a step being planned can count on.
    private var queuedOnFoot = false
    /// The share of stops beside a piece she rubs along it, and of jumps onto a tall one she first reaches up.
    var furnitureChance: Float = 0.35
    private var lastRub = -Float.infinity
    private var lastReach = -Float.infinity
    private var plannedOnFoot: Bool { steps.isEmpty ? oneOnFoot : queuedOnFoot }
    /// She has stopped for a look once on this trip already.
    private var paused = false
    /// Room units of floor in the legs queued for this trip so far.
    private var walked: Float = 0
    private var free = false
    /// In a jump's flight, the height in the room of the origin she would have on the surface beneath her.
    private var flightGround: Float?
    private var wiggle: Float = 0
    private var tread = SIMD2<Float>.zero
    private var frame: BodyFrame
    private var last: (at: SIMD3<Float>, yaw: Float)
    private var steady: (y: Float, pitch: Float, roll: Float) = (0, 0, 0)
    private var tailTrack: [(at: SIMD3<Float>, dt: Float)] = []
    private var tailPush = SIMD3<Float>.zero
    private var seatAmount: Float = 1
    /// How far her sitting and lying bodies settle below where she stands while she rests at home, in room units: her
    /// bed's dish lies lower than the ring her paws stand on (`HomeCatAnchors.bedNestle`). 0 elsewhere.
    var homeNestle: Float = 0 {
        didSet { if homeNestle != oldValue { placeBodies() } }
    }
    /// Where her one body stands in her bed from her standing origin, in room units in her own frame (x to her right,
    /// y up, z back): the standing origin is made for the released standing splat, whose paws reach the ring; her
    /// one body stands diagonally across the dish, and up there it would float 3 cm over it. Zero elsewhere.
    var homeStand: SIMD3<Float> = .zero {
        didSet { if homeStand != oldValue { placeBodies() } }
    }
    /// The bed she rests in at home (its catalogue id), whose rim her one body lays her tail over; nil without one.
    var homeBed: String?

    /// The bed she is in now: her home's while she is at home, the place's while she is at one with a bed.
    private var bedHere: String? {
        if simd_distance(group.position, home) < Self.homeReach { return homeBed }
        guard let away, let bed = away.bed, let seat = away.path.last?.at,
              simd_distance(group.position, seat) < Self.homeReach else { return nil }
        return bed
    }

    /// The share of `homeNestle` her resting bodies are down by now: eased in as she settles, gone as she stands.
    private var nestled: Float = 1
    /// Whether she was at home when her bodies were last placed, for `homeStand`, which holds only there.
    private var placedAtHome = true
    /// Seconds she takes to settle into her bed once her sitting or lying body shows.
    private static let nestleTime: Float = 0.45
    /// Nearer her home than this, in room units, she is resting at home.
    private static let homeReach: Float = 0.002
    /// Seconds her sitting and standing bodies take to dissolve into each other; 0 cuts in one frame.
    var dissolve: Float = 0
    /// Whether she has an attention of her own (`liven`): she looks at where she is going before she gets up,
    /// looks about on arriving, and her head and ears stay alive on the move.
    var lively: Bool { behavior.noticing != nil }
    /// What stands in the room that she may look at: where, in room units, and how much she cares for it.
    var interests: [(id: String, at: SIMD3<Float>, weight: Float)] = []
    private var nextInterests: Float = 0
    private var mixing: (time: Float, seated: Bool)?
    private var change: Change?
    /// Her speed along the floor and her turning as she walks, carried from one leg into the next.
    private var travel: (speed: Float, turn: Glide) = (0, Glide(value: 0))
    private var squash: (value: Float, speed: Float, goal: Float, shown: Float) = (0, 0, 0, 0)
    private var lean: (value: Float, speed: Float, goal: Float) = (0, 0, 0)
    private var breath = Breath()
    private var effort: Float = 0
    private var lying = false
    private var viewer: SIMD3<Float>?
    /// Where her spine bends sitting, and the floor under it, in the standing cat's model space.
    private let spine: SIMD3<Float>
    private let floor: SIMD3<Float>

    /// `group` is what she moves and turns, `scale` turns model units into room units. She starts sitting at the
    /// route's end (or at `group` without a route) facing `rests[1]`; a route runs from the first resting spot to the
    /// second, `rests` being her yaws at those two spots.
    /// `holdBodies` with `one`: the seated and lying splats draw her while her one body holds their poses.
    init(group: Entity, standing: CatRig, seated: CatRig, bodies: [NookiRestPose: CatRig] = [:], one: CatOneBody? = nil,
         holdBodies: Bool = false, scale: Float, rests: [Float], route: [Waypoint] = [], wandering: Bool) {
        self.group = group
        self.standing = standing
        self.seated = seated
        self.one = one
        holdsOnBodies = one != nil && holdBodies
        one?.breathesInLoaf = !holdsOnBodies
        let holds = holdsOnBodies
        self.bodies = bodies.filter { pose, _ in
            pose != .sit && (one == nil || holds || one?.canGo(to: pose.rawValue, from: CatOneBody.home) == false)
        }
        self.scale = scale
        walkFactor = one?.walkSpeed.map { $0 * scale / CatPace.usual.walkSpeed } ?? 1
        self.wandering = wandering
        behavior = CatBehavior(tailJoints: seated.pose.tail.count)
        gait = Gait(standing.legs, speed: CatPace.usual.walkSpeed / scale)
        tailSpring = TailSpring(standing.tailDirections)
        yaw = rests[rests.count - 1]
        homeYaw = yaw
        if let end = route.last { group.position = end.at }
        home = group.position
        // The route runs from the far end home; the way out is the same points backwards, each reached the way the
        // one after it was.
        let out = Array(route.reversed())
        main = route.count > 1 ? Destination(id: "main", path: (1..<out.count).map { Waypoint(at: out[$0].at, move: out[$0 - 1].move) },
                                             rest: rests[0]) : nil
        frame = BodyFrame(at: group.position, yaw: yaw, scale: scale)
        last = (group.position, yaw)
        spine = seated.spineMid + seated.mount
        floor = [spine.x, 0, spine.z]
        wait = Float.random(in: 6..<12)
        seated.entity?.position = seated.mount
        if let one { one.entity?.position = one.mount }
        fade(1)
    }

    /// Every entity she may be drawn with.
    var entities: [Entity] {
        ([standing, seated] + bodies.values).compactMap(\.entity) + [one?.entity].compactMap { $0 }
    }

    var moving: Bool { !steps.isEmpty }
    /// Nothing but her breath, head, ears and tail moves: no step, change of posture or swap of bodies is under way.
    /// Only then may her splats be skinned at less than every frame.
    private var isStill: Bool { steps.isEmpty && change == nil && mixing == nil && one?.isPlaying != true }

    /// Gives her an attention that plays the same for the same `seed`, or takes it away with nil.
    func liven(seed: UInt64?) {
        guard (seed != nil) != lively else { return }
        behavior.noticing = seed.map(CatNoticing.init)
        behavior.fidgeting = seed.map(CatFidgeting.init)
        behavior.tail = seed.map { _ in CatTail() }
    }

    /// `point` in the room as her attention takes it: radians from straight ahead of her body, and above her eyes.
    private func bearing(to point: SIMD3<Float>) -> (bearing: Float, elevation: Float) {
        let d = point - group.position
        let turn = facing(d.x, d.z) - yaw
        let eyes = standing.eyes.y * scale
        return (atan2(sin(turn), cos(turn)), atan2(d.y - eyes, max(hypot(d.x, d.z), 1e-3)))
    }

    /// Her interests as they lie from her now, a few times a second.
    private func updateInterests(_ dt: Float) {
        nextInterests -= dt
        guard lively, nextInterests <= 0 else { return }
        nextInterests = 0.25
        behavior.ambient = interests.compactMap { interest in
            // What she stands on or beside is not something to look across the room at.
            guard simd_distance(interest.at, group.position) > 0.12 else { return nil }
            let at = bearing(to: interest.at)
            return CatStimulus(.place(interest.id), .seen, bearing: Double(at.bearing), elevation: Double(at.elevation),
                               salience: Double(interest.weight), hold: 3)
        }
    }
    var canTrip: Bool { main != nil }
    /// The destination she is at or on her way to, nil at home.
    var place: String? { away?.id }
    /// Her heading in the room, 0 facing -z.
    var heading: Float { yaw }
    /// Where she stands in the room.
    var at: SIMD3<Float> { group.position }
    /// The height in the room her origin would have on what she stands or rests on: in her bed, its dish below the
    /// ring her paws stand on; in a jump, the surface she leaves until she is nearly over the one she lands on.
    var ground: Float {
        if let flightGround { return flightGround }
        let atHome = simd_distance(group.position, home) < Self.homeReach
        return group.position.y - (atHome ? homeNestle : 0)
    }

    func pet() {
        behavior.pet()
    }

    /// Rests her in `pose`: a lying splat is cut to in one frame with a little squash as she settles, as the web lab
    /// does; without one she lies down in her loaf on the standing splat. Only while she is still.
    func settle(_ pose: NookiRestPose) {
        takeOver()
        guard !moving, pose != rest else { return }
        if let one {
            let wasOff = restBody != nil
            rest = pose
            lying = false
            // To or from a lying splat she cuts in one frame, with the settle squash, as she does without her one body.
            if wasOff || restBody != nil {
                settleTime = 0
                fade(seatAmount)
            }
            guard restBody == nil else { return }
            // A pose with neither a clip nor a splat (the Simulator draws no splats) she rests in her loaf for.
            let reachable = one.canGo(to: pose.rawValue, from: CatOneBody.home)
            one.go(to: reachable ? pose.rawValue : NookiRestPose.loaf.rawValue)
            return
        }
        let from = rest
        rest = pose
        if pose != .sit, bodies[pose] == nil { needsBody?(pose) }
        if bodies[pose] != nil || bodies[from] != nil {
            settleTime = 0
            if lying { getUp() } else { fade(seatAmount) }
        }
        if bodies[pose] == nil {
            if pose == .sit, lying { getUp() }
            if pose != .sit, !lying { lieDown() }
        }
    }

    /// Gives her a lying body loaded after she was built, or takes one she is not resting in back with nil.
    func setBody(_ pose: NookiRestPose, _ rig: CatRig?) {
        guard one == nil, pose != .sit, rig != nil || pose != rest else { return }
        bodies[pose] = rig
        if let rig { rig.entity?.position = rig.mount }
        takeOver()
    }

    /// A body that came while she lay in her loaf on the standing splat is cut to in one frame.
    private func takeOver() {
        guard !moving, lying, rest != .sit, bodies[rest] != nil else { return }
        lying = false
        posture = .sit
        settleTime = 0
        fade(1)
    }

    /// Gets up for a couple of paw pats on what she is on, and sits again.
    func pats() {
        guard !moving else { return }
        leaveBody()
        if moveOnOne(OneMove.highFive) { return }
        standUp()
        pat()
        sitDown()
    }

    /// Gets up and drops into a low crouch, rump up and wiggling, and sits again.
    func crouch() {
        guard !moving else { return }
        leaveBody()
        if moveOnOne(OneMove.bow) { return }
        standUp()
        var low = Posture.stand
        low.lift = -0.02
        low.pitch = -0.3
        low.bend = 0.05
        low.headPitch = 0.3
        low.fore = [0, -0.03]
        low.tail = [0.4, 0.2, 0.1]
        leaveOneOnFoot()
        add(1.8) { [unowned self] u in
            let t = u * 1.8
            keyframes([(0, .stand), (0.35, low), (1.45, low), (1.8, .stand)], t)
            if t > 0.35 && t < 1.45 { posture.lift += 0.0025 * sin(t * 26) }
        }
        sitDown()
    }

    /// Gets up for one quick hop forward onto the fore paws, and sits again.
    func hop() {
        guard !moving else { return }
        leaveBody()
        if let one, one.walks, one.base(of: CatAction.pounce.rawValue) == CatOneBody.stand,
           let length = one.length(of: CatAction.pounce.rawValue) {
            let from = group.position
            standUp()
            jumpOnOne(one, CatAction.pounce.rawValue, from, hopLanding(from: from), length: length)
            sitDown()
            return
        }
        standUp()
        var air = Posture.stand
        air.lift = 0.035
        air.pitch = 0.3
        air.headPitch = 0.1
        air.fore = [0.04, -0.03]
        air.tail = [0.5, 0.3, 0.1]
        leaveOneOnFoot()
        add(0.7) { [unowned self] u in
            keyframes([(0, .stand), (0.25, air), (0.5, .stand), (0.7, .stand)], u * 0.7)
        }
        sitDown()
    }

    /// Gets up and turns a full circle on the spot after her tail, and sits again facing as before.
    func spin() {
        guard !moving else { return }
        leaveBody()
        if moveOnOne(OneMove.spin) { return }
        standUp()
        planYaw = yaw
        let home = yaw
        for third in 1...3 { turn(home + Float(third) * 2 * .pi / 3) }
        turn(home)
        sitDown()
    }

    /// One of her habits, now: played by her one body's clip for it where it has one for the pose she is in and she is
    /// still, her behaviour still shutting her lids and moving her ears over it; otherwise drawn by her behaviour alone.
    func perform(_ act: CatBehavior.Act) {
        behavior.perform(act)
        if case .groom = act, let wash = Self.washes.shuffled().first(where: canPlay) { return play(wash) }
        guard let action = Self.clip(for: act) else { return }
        play(action)
    }

    /// The ways she washes, one picked each time she grooms.
    private static let washes: [CatAction] = [.groom, .groomFlank]

    /// Whether her one body can play `action` now: she is still, and it has a clip for it from the pose she is in.
    func canPlay(_ action: CatAction) -> Bool { canPlay(action.rawValue) }

    /// Whether she can rest in a loaf with her breathing loop: her one body has one.
    var canLoaf: Bool { one?.length(of: CatAction.loaf.rawValue) != nil }

    /// Seconds `action`'s clip lasts on her one body, nil where it has none.
    func length(of action: CatAction) -> Float? { one?.length(of: action.rawValue) }

    /// Plays `action` on her one body, if she can now.
    func play(_ action: CatAction) {
        guard canPlay(action) else { return }
        one?.perform(action.rawValue)
        // Her happy clip dips her head as for a slow blink, the lids shut from 45% of the way in; the rig has no lids
        // of its own, so her behaviour shuts them then.
        if action == .happy, let length = one?.length(of: action.rawValue) {
            behavior.blinkSlowly(in: max(Self.happyBlinkShare * length - Self.slowBlinkShut, 0))
        }
    }

    private static let happyBlinkShare: Float = 0.45
    /// Seconds a slow blink takes to shut the lids (CatBehavior).
    private static let slowBlinkShut: Float = 0.5

    private func canPlay(_ clip: String) -> Bool {
        guard let one, !moving, !one.isPlaying else { return false }
        return one.base(of: clip) == one.shown
    }

    /// The `CatAction` clip that plays `act` on her one body, if any does.
    private static func clip(for act: CatBehavior.Act) -> CatAction? {
        switch act {
        case .yawn: .yawn
        case .listen: .perk
        case .twitch: .twitch
        case .flick: .tailFlick
        case .groom: .groom
        case .tilt: .headTilt
        case .track: .look
        case .lookUp: .lookUp
        case .slowBlink: .slowBlink
        case .curl, .shake, .chatter, .doze: nil
        }
    }

    /// Up from sitting to eat by her one body's clip, `rounds` times over, then down again; `sniffing` first, at food
    /// just put down. False where it has no eating clip.
    func eat(rounds: Int, sniffing: Bool = false) -> Bool {
        let eat = CatAction.eat.rawValue
        guard !moving, let one, one.walks, one.base(of: eat) == CatOneBody.stand else { return false }
        leaveBody()
        standUp()
        if sniffing { sniffOnOne() }
        for _ in 0..<rounds { playOnOne(eat) }
        sitDown()
        return true
    }

    /// `action` on her one body from sitting: played there, or up for it and down again after. False where it has no
    /// clip for it.
    @discardableResult
    func perform(move action: CatAction) -> Bool {
        guard !moving else { return false }
        leaveBody()
        return moveOnOne(action.rawValue)
    }

    /// A sniff at what is before her, on her feet, where her one body has the clip.
    private func sniffOnOne() {
        let sniff = CatAction.sniff.rawValue
        guard let one, plannedOnFoot, one.base(of: sniff) == CatOneBody.stand else { return }
        playOnOne(sniff)
    }

    /// Now and then, facing a tall piece she is about to jump onto, she first rears up against it.
    private func reachUp() {
        let reach = CatAction.reachUp.rawValue
        guard let one, plannedOnFoot, one.base(of: reach) == CatOneBody.stand, time - lastReach >= Self.reachGap,
              behavior.draw(0...1) < furnitureChance
        else { return }
        lastReach = time
        playOnOne(reach)
    }

    /// Now and then, stopping on the floor with a piece right at her left, she rubs her side along it.
    private func rubAlong(at point: SIMD3<Float>, facing heading: Float) {
        let rub = CatAction.rubSide.rawValue
        guard let one, let avoid, plannedOnFoot, point.y < floorTop, one.base(of: rub) == CatOneBody.stand,
              time - lastRub >= Self.rubGap, behavior.draw(0...1) < furnitureChance
        else { return }
        let side = point + simd_quatf.y(heading).act([-Self.rubReach, 0, 0])
        guard avoid.isSolid(at: (Double(side.x), Double(side.z))) else { return }
        lastRub = time
        playOnOne(rub)
    }

    /// Room units a jump has to rise for the piece to be tall enough to reach up against.
    private static let tallRise: Float = 0.25
    /// Room units at most from where she springs to where she lands for the piece to be within her reach.
    private static let reachAcross: Float = 0.3
    /// Room units from her middle to her left at which a piece is near enough to rub against: her shoulder and the
    /// margin her stops keep from pieces, and a little.
    private static let rubReach: Float = 0.11
    /// Seconds between rubs, and between reaches up, at the least.
    private static let rubGap: Float = 300
    private static let reachGap: Float = 600

    /// Her one body's moves that are no `CatAction`: the tricks she is taught.
    private enum OneMove {
        static let highFive = "highFive"
        static let bow = "bow"
        static let spin = "spin"
        static let pat = "pat"
    }

    /// `move` on her one body, where it has a clip for it: played sitting, or up for it and down again after.
    /// False where it has none, for the standing splat to do instead.
    private func moveOnOne(_ move: String) -> Bool {
        guard let one, let base = one.base(of: move) else { return false }
        switch base {
        case CatOneBody.home:
            playOnOne(move)
        case CatOneBody.stand where one.walks:
            standUp()
            playOnOne(move)
            sitDown()
        default:
            return false
        }
        return true
    }

    /// Plays `move` on her one body, once she gets to it, and waits for it to end.
    private func playOnOne(_ move: String) {
        guard let one else { return }
        var started = false
        add(until: { _ in
            guard started else {
                started = true
                one.perform(move)
                return false
            }
            return !one.isPlaying
        })
    }

    /// Back from a lying splat to the seated one in one frame, before she gets up.
    private func leaveBody() {
        if let one { return leaveOne(one) }
        guard rest != .sit else { return }
        if bodies[rest] != nil { settleTime = 0 }
        rest = .sit
        fade(seatAmount)
    }

    /// Back to sitting on her one body by its clips before she gets up, resting as she was until it is done.
    private func leaveOne(_ one: CatOneBody) {
        let wasOff = restBody != nil
        rest = .sit
        lying = false
        if wasOff {
            settleTime = 0
            fade(seatAmount)
        }
        guard one.shown != CatOneBody.home else { return }
        one.go(to: CatOneBody.home)
        add(until: { [unowned self] _ in
            lingering = true
            return !one.isPlaying
        })
    }

    /// Moves where she rests and the way to the route's far end, as the player moves the bed and the tree. She is set
    /// down at the new place at once when anything changed.
    func rehome(at position: SIMD3<Float>, yaw: Float, main next: Destination?) {
        let samePath = main?.path.map(\.at) == next?.path.map(\.at) && main?.rest == next?.rest
        guard position != home || yaw != homeYaw || !samePath else { return }
        home = position
        homeYaw = yaw
        main = next
        snapHome()
    }

    /// Back on her bed at once, sitting, with whatever she was doing dropped.
    func snapHome() {
        steps = []
        chased = nil
        travel = (0, Glide(value: 0))
        away = nil
        lying = false
        rest = .sit
        posture = .sit
        stepping = false
        change = nil
        tread = .zero
        squash.goal = 0
        lean.goal = 0
        group.position = home
        yaw = homeYaw
        sleepTurned = Glide(value: 0)
        planYaw = homeYaw
        last = (home, homeYaw)
        nestled = 1
        oneOnFoot = false
        queuedOnFoot = false
        one?.show(CatOneBody.home)
        one?.relax()
        placeBodies()
        fade(1)
    }

    /// Model-space point she sees whoever watches her from.
    func watch(_ point: SIMD3<Float>) {
        viewer = point
        behavior.watch(point)
    }

    /// Looks toward a finger `offset` from her head on screen, in about -1 to 1 across it, x right and y down; nil
    /// once it lifts. The point lies in front of her eyes, toward the camera, shifted across the camera's view.
    func follow(_ offset: SIMD2<Float>?) {
        guard let offset, let viewer else { return behavior.lookAt(nil) }
        let eyes = standing.eyes
        let back = simd_normalize(viewer - eyes)
        let right = simd_normalize(simd_cross([0, 1, 0], back))
        let up = simd_cross(back, right)
        behavior.lookAt(eyes + 0.3 * (back + right * offset.x - up * offset.y))
    }

    /// Sets off to the route's other end now, or back home from wherever she is; `stretch` forces the stretch first.
    func trip(stretch: Bool = false) {
        guard let main else { return }
        go(to: away == nil ? main : nil, stretch: stretch)
    }

    /// Takes her to `destination`, or home with nil. From one destination to another she only climbs down to the
    /// floor and crosses it, instead of going back to her resting spot first.
    func go(to destination: Destination?, stretch: Bool = false) {
        guard !moving, destination?.id != away?.id else { return }
        // With no way there she stays where she is, rather than walk through what stands in the way.
        guard let legs = plan(to: destination) else {
            wait = max(wait, 5)
            return
        }
        chased = nil
        planYaw = yaw
        behavior.stir(0.2)
        leaveBody()
        paused = false
        walked = 0
        if lively { regard(destination?.path.last?.at ?? home) }
        standUp()
        if stretch { self.stretch() }
        for leg in legs { self.leg(leg.from, leg.to, leg.move) }
        if destination?.sniff == true {
            sniffOnOne()
        } else if let last = legs.last {
            rubAlong(at: last.to, facing: facing(last.to.x - last.from.x, last.to.z - last.from.z))
        }
        if let arrive = destination?.arrive { add(0.01) { _ in arrive() } }
        if destination?.play == true { pat() }
        if lively { survey() }
        turn(destination?.rest ?? homeYaw)
        sitDown()
        away = destination
    }

    /// Before she gets up to go somewhere she looks at it: ears, then head, a lean toward it. Somewhere behind
    /// her the head turns as far as it goes and the body comes round once she is up.
    private func regard(_ point: SIMD3<Float>) {
        var left: Float?
        add(until: { [unowned self] dt in
            lingering = true
            guard let l = left else {
                let seconds = behavior.draw(pace.regard)
                guard seconds > 0 else { return true }
                let at = bearing(to: point)
                behavior.notice(.destination, .own, bearing: at.bearing, elevation: at.elevation, salience: 0.85,
                                hold: seconds + 2)
                left = seconds
                return false
            }
            left = l - dt
            return l - dt <= 0
        })
    }

    /// Arrived, she stands and looks about before she turns to sit.
    private func survey(atMost seconds: Float = .infinity) {
        var left: Float?
        add(until: { [unowned self] dt in
            guard pace.surveys else { return true }
            lingering = true
            behavior.lose(.destination)
            let l = left ?? min(behavior.survey(), seconds)
            left = l - dt
            return l - dt <= 0
        })
    }

    /// Where what she chases was when she last planned her way to it, and how long she has stood there since.
    private var chased: (point: SIMD3<Float>, idle: Float)?
    /// How much faster than her walk she runs after something far off.
    private static let dash: Float = 1.7

    /// Runs her after `point` on the floor from wherever she is, and again whenever it has moved: she takes the new
    /// way without stopping, runs while it is far and slows closing in, and stays on her feet when she gets there,
    /// sitting down only once it has kept still a while. Ignored while she does anything but chase.
    func chase(_ point: SIMD3<Float>, id: String) {
        if moving {
            guard steps.contains(where: \.chase) else { return }
            if let chased, simd_distance(chased.point, point) < 0.03 { return }
        }
        // With no way round to it she keeps to what she was doing.
        guard let corners = detour(group.position, point) else { return }
        if moving {
            steps.removeAll(where: \.chase)
        } else {
            planYaw = yaw
            behavior.stir(0.2)
            leaveBody()
            standUp()
        }
        chased = (point, 0)
        var from = group.position
        for corner in corners + [point] {
            walk(from, corner, chase: true)
            from = corner
        }
        away = Destination(id: id, path: [Waypoint(at: point, move: .jump)], rest: yaw)
    }

    /// Springs onto `point` from where she stands, with the crouch and wiggle of a jump, and pats what she landed
    /// on; from a paw's reach she only pats. Only while she is still.
    func pounce(on point: SIMD3<Float>, id: String) {
        guard !moving else { return }
        let here = group.position
        planYaw = yaw
        leaveBody()
        standUp()
        if simd_distance(here, point) > 0.05 {
            turn(facing(point.x - here.x, point.z - here.z))
            jump(here, point)
        }
        pat()
        chased = (point, 0)
        away = Destination(id: id, path: [Waypoint(at: point, move: .jump)], rest: yaw)
    }

    /// Height below which a waypoint counts as standing on the floor.
    var floorTop: Float = 0.04
    /// A round obstacle on the floor, center and radius in the floor plane, that walks between destinations go around.
    var keepOut: (center: SIMD2<Float>, radius: Float)?
    /// What the player has stood on the floor: walks between destinations take the route around it.
    var avoid: Occupancy?

    private struct Leg {
        let from, to: SIMD3<Float>
        let move: Waypoint.Move
    }

    /// Every leg of the way to `destination`, or home with nil, from where she is: from one destination to another
    /// only down to the floor and across it. Nil when what stands on the floor leaves her no way.
    private func plan(to destination: Destination?) -> [Leg]? {
        let points = [Waypoint(at: home)] + (away?.path ?? [])
        if let destination, away != nil, let exit = floorExit(points), let entry = floorEntry(destination.path) {
            let join = destination.path[entry].at
            guard let down = retrace(points, downTo: exit), let across = floorLegs(from: points[exit].at, to: join),
                let on = follow(destination, from: entry + 1, at: join)
            else { return nil }
            return down + across + on
        }
        guard let back = retrace(points, downTo: 0) else { return nil }
        guard let destination else { return back }
        return follow(destination, from: 0, at: home).map { back + $0 }
    }

    /// Back along the way she came, each leg crossed the way it was reached, until she stands on `points[index]`.
    private func retrace(_ points: [Waypoint], downTo index: Int) -> [Leg]? {
        var way: [Leg] = []
        for i in stride(from: points.count - 1, to: index, by: -1) {
            guard let next = legs(from: points[i].at, to: points[i - 1].at, points[i].move) else { return nil }
            way += next
        }
        return way
    }

    /// One leg; a walk along the floor goes round what the player stood in the way (found when she sets off).
    private func legs(from: SIMD3<Float>, to: SIMD3<Float>, _ move: Waypoint.Move) -> [Leg]? {
        guard move == .walk, avoid != nil, from.y < floorTop, to.y < floorTop else {
            return [Leg(from: from, to: to, move: move)]
        }
        return floorLegs(from: from, to: to)
    }

    private func floorLegs(from: SIMD3<Float>, to: SIMD3<Float>) -> [Leg]? {
        guard let corners = detour(from, to) else { return nil }
        var at = from
        return (corners + [to]).map { corner in
            defer { at = corner }
            return Leg(from: at, to: corner, move: .walk)
        }
    }

    private func follow(_ destination: Destination, from index: Int, at start: SIMD3<Float>) -> [Leg]? {
        var way: [Leg] = []
        var from = start
        for point in destination.path[index...] {
            guard let next = legs(from: from, to: point.at, point.move) else { return nil }
            way += next
            from = point.at
        }
        return way
    }

    /// The last floor point on the way out to where she is: as far as she needs to come back.
    private func floorExit(_ points: [Waypoint]) -> Int? {
        points.indices.dropFirst().last { points[$0].at.y < floorTop }
    }

    /// The floor point a destination's path is joined at: the one its last jump takes off from, else its last on
    /// the floor.
    private func floorEntry(_ path: [Waypoint]) -> Int? {
        let takeoff = path.indices.dropLast().last { path[$0].at.y < floorTop && path[$0 + 1].move == .jump }
        return takeoff ?? path.indices.last { path[$0].at.y < floorTop }
    }

    /// Corners of the walk from `a` to `b` round what stands on the floor, nil when that leaves no way. With no
    /// floor plan, corners around `keepOut` when the straight walk would cross it, always on its front (+z) side,
    /// where the floor is open; each new leg is checked again once.
    private func detour(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> [SIMD3<Float>]? {
        guard let avoid else { return around(a, b) }
        return avoid.route(from: (Double(a.x), Double(a.z)), to: (Double(b.x), Double(b.z)))?
            .map { SIMD3(Float($0.x), a.y, Float($0.z)) }
    }

    private func around(_ a: SIMD3<Float>, _ b: SIMD3<Float>, depth: Int = 2) -> [SIMD3<Float>] {
        guard let keepOut, depth > 0 else { return [] }
        let a2 = SIMD2(a.x, a.z), d = SIMD2(b.x, b.z) - a2
        let t = simd_clamp(simd_dot(keepOut.center - a2, d) / max(simd_length_squared(d), 1e-6), 0, 1)
        var side = a2 + t * d - keepOut.center
        guard simd_length(side) < keepOut.radius else { return [] }
        if side.y < 0 || simd_length(side) < 1e-4 { side.y = abs(side.y) + 0.05 }
        let flat = keepOut.center + simd_normalize(side) * keepOut.radius * 1.45
        let corner = SIMD3(flat.x, a.y, flat.y)
        return around(a, corner, depth: depth - 1) + [corner] + around(corner, b, depth: depth - 1)
    }

    func update(_ dt: Float) {
        time += dt
        settleTime += dt
        // Wandering she sets off now and then; otherwise she still comes home from wherever she was sent.
        if !directed, !moving, wandering && canTrip || away != nil {
            wait -= dt
            if wait <= 0 {
                if wandering { trip(stretch: Float.random(in: 0..<1) < 0.6) } else { go(to: nil) }
            }
        }
        stepping = false
        lingering = false
        free = false
        flightGround = nil
        gaze = 0
        lead = 0
        if !steps.isEmpty {
            steps[0].time += dt
            let step = steps[0]
            let done: Bool
            if let open = step.open {
                done = open(dt)
            } else {
                let u = min(step.time / step.duration, 1)
                step.run(u)
                done = u >= 1
            }
            if done { steps.removeFirst() }
            // A step that ends by handing over to the next has not moved her this frame; the next one does.
            if done, step.open != nil, let next = steps.first?.open {
                steps[0].time += dt
                if next(dt) { steps.removeFirst() }
            }
            if steps.isEmpty, lively, !lying { behavior.settle() }
            if steps.isEmpty { wait = Float.random(in: 10..<22) * lerp(1.6, 0.6, behavior.mood.energy) }
        }
        if !moving, let c = chased {
            // What she chased has kept still long enough: she sits down by it.
            chased = c.idle + dt < 1.2 ? (c.point, c.idle + dt) : nil
            if chased == nil { sitDown() }
        }
        advanceChange(dt)
        advanceMix(dt)
        // Tired she lies down to doze, and gets up again once rested.
        if !directed && !moving && !lying && behavior.drowse > 0.7 && behavior.mood.energy < 0.3 { lieDown() }
        else if !directed && !moving && lying && behavior.mood.energy > 0.5 { getUp() }
        takeOver()
        behavior.napping = lying || rest != .sit
        behavior.moving = moving && !lingering
        updateInterests(dt)
        // Walking winds her a little, jumping more; resting she gets her breath back over half a minute or so.
        let winding: Float = free ? 0.6 : stepping ? 0.1 : 0
        effort = winding > 0 ? min(1, effort + winding * dt) : effort * exp(-dt / 12)
        sleepTurned.follow(rest == .sleep ? sleepTurn : 0, rate: Self.sleepTurnRate, dt)
        let facing = yaw + sleepTurned.value
        group.orientation = .y(facing)
        if dt > 0 {
            frame.velocity = (group.position - last.at) / dt
            frame.yawRate = (facing - last.yaw) / dt
        }
        frame.at = group.position
        frame.yaw = facing
        last = (group.position, facing)
        behavior.update(dt, eyes: standing.eyes)
        rested.follow(moving && !lingering ? 0 : 1, rate: 7, dt)
        pose(dt)
        updateSeat(headPitch: standing.pose.headPitch - posture.headPitch, dt)
        updateSquash(dt)
        updateNestle(dt)
    }

    /// Lowers her resting bodies into her bed at home, easing in so she is seen to settle; on the standing splat she
    /// is at once where her paws are, and on her one body she eases out as its clip stands her up. Writes a position
    /// only when it changes.
    private func updateNestle(_ dt: Float) {
        let atHome = simd_distance(group.position, home) < Self.homeReach
        let oneOnFeet = one?.isOnFeet ?? false
        let goal: Float = seatAmount > 0.5 && !oneOnFoot && !oneOnFeet && atHome && homeNestle > 0 ? 1 : 0
        let next: Float
        if goal == 1 {
            next = min(1, nestled + dt / Self.nestleTime)
        } else if oneOnFeet {
            // Her one body's clip stands her up out of the dish: she rises from it as her legs straighten, and
            // sitting down she settles into it only once the clip has seated her, so standing paws stay on the ring.
            next = max(0, nestled - dt / Self.nestleTime)
        } else {
            next = 0
        }
        guard next != nestled || atHome != placedAtHome else { return }
        nestled = next
        placedAtHome = atHome
        placeBodies()
    }

    /// Her resting bodies `mount` from her standing origin, lowered by as much of `homeNestle` as she has settled.
    private func placeBodies() {
        let eased = nestled * nestled * (3 - 2 * nestled)
        let down = SIMD3<Float>(0, homeNestle * eased / scale, 0)
        seated.entity?.position = seated.mount - down
        for rig in bodies.values { rig.entity?.position = rig.mount - down }
        // Standing in her bed she is wherever her one body stands there; settled, the nestle takes her down instead.
        let standing = placedAtHome ? homeStand * (1 - eased) / scale : .zero
        if let one { one.entity?.position = one.mount - down + standing }
        guard holdsOnBodies, let one else { return }
        for (pose, place) in one.holds {
            guard let entity = holdBody(pose)?.entity else { continue }
            entity.position = one.mount + place.shift - down
            entity.orientation = .y(place.yaw)
        }
    }

    private func advanceChange(_ dt: Float) {
        guard var c = change else { return }
        c.time += dt
        let u = min(c.time / c.duration, 1)
        posture = .blend(c.from, c.to, u, c.order)
        // Each hind paw lifts while it is on its way.
        func lift(_ range: ClosedRange<Float>) -> Float { Self.pawStep * sin(c.order.share(range, u) * .pi) }
        let steps = c.from.hind.y + c.from.hindSplit != c.to.hind.y + c.to.hindSplit
        tread = steps ? [lift(c.order.hindLeft), lift(c.order.hindRight)] : .zero
        change = u < 1 ? c : nil
    }

    /// The squash eases to its goal as a lightly damped spring, so she bounces once coming out of it. A still cat
    /// writes no scale.
    private func updateSquash(_ dt: Float) {
        let n = max(1, Int((dt * 120).rounded(.up)))
        let h = dt / Float(n)
        if lean.goal != 0 || lean.value != 0 || lean.speed != 0 {
            for _ in 0..<n {
                lean.speed += (11 * 11 * (lean.goal - lean.value) - 2 * 0.8 * 11 * lean.speed) * h
                lean.value += lean.speed * h
            }
            if lean.goal == 0, abs(lean.value) < 5e-4, abs(lean.speed) < 5e-3 { (lean.value, lean.speed) = (0, 0) }
        }
        guard squash.goal != 0 || squash.value != 0 || squash.speed != 0 else { return }
        for _ in 0..<n {
            squash.speed += (20 * 20 * (squash.goal - squash.value) - 2 * 0.5 * 20 * squash.speed) * h
            squash.value += squash.speed * h
        }
        if squash.goal == 0, abs(squash.value) < 5e-4, abs(squash.speed) < 5e-3 { (squash.value, squash.speed) = (0, 0) }
        guard squash.value != squash.shown else { return }
        squash.shown = squash.value
        let scale = SIMD3<Float>(1 + squash.value / 2, 1 - squash.value, 1 + squash.value / 2)
        standing.entity?.scale = scale
        seated.entity?.scale = scale
        one?.entity?.scale = scale
    }

    /// 1 shows the seated cat, 0 the standing one, cutting from one to the other halfway: their collars, bells and paws
    /// sit a little apart, so any frame showing both shows two of each.
    private func fade(_ amount: Float) {
        if mixing != nil {
            mixing = nil
            sitting?.components.remove(OpacityComponent.self)
            standing.entity?.components.remove(OpacityComponent.self)
        }
        seatAmount = amount
        let resting = amount > 0.5
        let body = restBody
        seated.entity?.isEnabled = resting && body == nil && one == nil
        for (pose, rig) in bodies { rig.entity?.isEnabled = resting && body == pose }
        one?.entity?.isEnabled = resting && body == nil
        standing.entity?.isEnabled = !resting
        showHold()
    }

    /// The lying splat that draws her where she rests: the one for `rest` without her one body, and with it only for a
    /// pose it has no clip to.
    private var restBody: NookiRestPose? {
        guard rest != .sit, bodies[rest] != nil else { return nil }
        guard let one else { return rest }
        return one.canGo(to: rest.rawValue, from: CatOneBody.home) ? nil : rest
    }

    /// The splat made for `pose` of her one body, where she holds that pose on it.
    private func holdBody(_ pose: String) -> CatRig? {
        guard holdsOnBodies else { return nil }
        switch NookiRestPose(rawValue: pose) {
        case .sit: return seated
        case .loaf: return bodies[.loaf]
        case .sleep: return bodies[.sleep]
        case nil: return nil
        }
    }

    /// Fades the splat for the pose her one body is coming into in over it, from `holdFade` before her clips bring her
    /// there, and out again over the start of the next clip or step.
    private func advanceHold(_ one: CatOneBody, _ dt: Float) {
        guard holdsOnBodies else { return }
        let settling = !moving && seatAmount > 0.5 && mixing == nil && !oneOnFoot && !one.isTurning && !one.isWalking
            && one.remaining <= Self.holdFade(one.shown)
        if var held = hold {
            let step = dt / Self.holdFade(held.pose)
            held.share = settling && held.pose == one.shown ? min(held.share + step, 1) : held.share - step
            hold = held.share > 0 ? held : nil
            if hold == nil { endHold(held.pose) }
        } else if settling, holdBody(one.shown) != nil {
            hold = (one.shown, 0)
        }
        showHold()
    }

    /// Her one body alone again after the splat for `pose` has faded out.
    private func endHold(_ pose: String) {
        holdBody(pose)?.entity?.isEnabled = false
        holdBody(pose)?.entity?.components.remove(OpacityComponent.self)
        one?.entity?.components.remove(OpacityComponent.self)
        one?.entity?.isEnabled = seatAmount > 0.5
    }

    /// Shows the splat holding her over her one body: over the first half of the fade it comes in over her one body,
    /// whole beneath it, and over the second her one body goes from beneath it, so she is never seen through and the
    /// splat on top never changes mid-way.
    private func showHold() {
        guard let hold, let rig = holdBody(hold.pose), let one, seatAmount > 0.5 else { return }
        let share = min(max(hold.share, 0), 1)
        func show(_ entity: Entity?, _ opacity: Float) {
            entity?.isEnabled = opacity > 0
            if opacity < 1 {
                entity?.components.set(OpacityComponent(opacity: opacity * opacity * (3 - 2 * opacity)))
            } else {
                entity?.components.remove(OpacityComponent.self)
            }
        }
        show(rig.entity, min(1, 2 * share))
        show(one.entity, min(1, 2 - 2 * share))
    }

    /// Shows her sitting body or her standing one in place of the other: at once, or over `dissolve` with the new
    /// one coming in over the old before the old goes, so she is never seen through.
    private func swap(seated on: Bool) {
        fade(on ? 1 : 0)
        guard mixTime > 0, restBody == nil else { return }
        mixing = (0, on)
        advanceMix(0)
    }

    private func advanceMix(_ dt: Float) {
        guard var m = mixing else { return }
        m.time += dt
        let u = min(m.time / mixTime, 1)
        guard u < 1 else { return fade(seatAmount) }
        mixing = m
        let (new, old) = m.seated ? (sitting, standing.entity) : (standing.entity, sitting)
        old?.isEnabled = true
        new?.components.set(OpacityComponent(opacity: min(1, 2 * u)))
        old?.components.set(OpacityComponent(opacity: min(1, 2 - 2 * u)))
    }

    /// Seconds her one body and the standing splat dissolve into each other where no clip takes her between sitting
    /// and standing: the two hold her differently, so a cut between them jumps. With such clips they cut, on a frame
    /// where both stand alike, since any frame showing both shows two cats.
    private static let oneMix: Float = 0.25

    private var mixTime: Float {
        guard let one else { return dissolve }
        return one.stands ? 0 : max(dissolve, Self.oneMix)
    }

    /// Longest she waits for her paws to come square before handing over to her one body to sit, so a paw that never
    /// settles cannot keep her standing.
    private static let squareUpLimit: Float = 1
    /// Seconds she eases from how she walked in to how the rig rests, which is how her one body stands.
    private static let squareUpTime: Float = 0.3

    /// What she sits in: her one body, or the seated splat.
    private var sitting: Entity? { one?.entity ?? seated.entity }

    /// Shows whichever of her two splats this walker last showed; the rigs are shared with other rooms' walkers.
    func show() {
        placeBodies()
        fade(seatAmount)
    }

    /// Writes the posture, gait, and the resting behavior as far as she is at rest, into the standing rig.
    private func pose(_ dt: Float) {
        gait.update(dt, frame, stepping: stepping, planted: !free)
        let g = gait.body()
        let s = posture
        let b = behavior.state
        let r = resting
        var p = standing.pose
        p.lift = s.lift + g.y
        p.back = s.back
        p.pitch = s.pitch + g.pitch
        p.roll = g.roll
        p.bend = s.bend
        p.wiggle = wiggle
        p.headSeat = s.seat
        // Walking she watches the floor ahead.
        lookPitch.follow(gaze, rate: 7, dt)
        // Turning, the head goes first and the body comes round after it.
        lookYaw.follow(lead, rate: 16, dt)
        // With an attention of her own she still looks at things on the move, within what the neck turns.
        let live: Float = lively ? 1 : 0
        let ahead = (lively ? 0.04 : 0.12) * noise(time * 0.5, 8) + lookYaw.value
        p.headPitch = s.headPitch + lerp(lookPitch.value + 0.6 * live * b.pitch, b.pitch, r)
        p.headYaw = lerp(min(max(ahead + live * b.yaw, -0.6), 0.6), b.yaw, r)
        p.headRoll = b.roll * max(r, 0.6 * live)
        steadyHead(&p, dt, g)
        settle(&p, dt, r)
        p.earLeft = b.earLeft * max(r, live)
        p.earRight = b.earRight * max(r, live)
        p.earsBack = b.earsBack * r
        // On the move the ears point ahead; the eyes blink whatever she does, but droop only at rest.
        p.earTurnLeft = lerp(-0.1 + live * b.earTurnLeft, b.earTurnLeft, r)
        p.earTurnRight = lerp(-0.1 + live * b.earTurnRight, b.earTurnRight, r)
        p.lidLeft = max(behavior.blink, b.lidLeft * r)
        p.lidRight = max(behavior.blink, b.lidRight * r)
        for (i, leg) in standing.legs.enumerated() {
            let offset = leg.fore ? s.fore : s.hind
            var foot = gait.foot(i)
            foot.y += offset.x + (leg.name == "leftHind" ? tread.x : leg.name == "rightHind" ? tread.y : 0)
            foot.z += offset.y + (leg.name == "leftHind" ? s.hindSplit.x : leg.name == "rightHind" ? s.hindSplit.y : 0)
            p.feet[i] = foot
        }
        // The tail rides high on the move and waves slowly, each joint a little later than the one before; on top of
        // that it swings with the body's turns, starts and landings.
        tailSpring.update(dt, tailPush)
        let tipLift = r * Posture.tipLiftShare(lift: s.lift)
        // Her mood carries the whole tail only while she stands tall: sitting, it lies round her on the floor.
        let raise = behavior.tailRaise * (1 - smoothstep(-s.lift, 0.008, 0.019))
        for i in p.tail.indices {
            let spring = tailSpring.joints[min(i, tailSpring.joints.count - 1)]
            let fi = Float(i)
            p.tail[i].sway = s.sway[min(i, s.sway.count - 1)]
                + lerp((0.06 + 0.05 * fi) * sin(time * 1.6 - fi * 0.8), b.tailSway[i], r)
            p.tail[i].lift = s.tail[min(i, s.tail.count - 1)] + 0.1 * gait.amount + b.tailLift[i] * tipLift + spring.lift
                + raise * (i == 0 ? 0.7 : i == 1 ? 0.35 : 0.1)
            p.tail[i].lean = spring.lean
        }
        standing.pose = p
        // Hidden, the standing skeleton still poses: the seated head and the tail's swing follow it.
        standing.update(skinning: seatAmount <= 0.5 || mixing != nil, paced: isStill)
        tailPush = tailForce(dt)
    }

    /// Poses the seated skeleton: head and ears as the standing one holds them, so the two heads stay on each other
    /// through a swap, `headPitch` being the standing head's own nod without its posture; the tail sweeps along the
    /// floor with the resting behavior. The model-space moves of chest and hips carry over too, shifted into the seated
    /// splat's space.
    private func updateSeat(headPitch: Float, _ dt: Float) {
        let s = standing.pose
        let b = behavior.state
        var p = seated.pose
        p.headYaw = s.headYaw
        p.headPitch = headPitch
        p.headRoll = s.headRoll
        p.headShift = s.headShift
        p.earLeft = s.earLeft
        p.earRight = s.earRight
        p.earsBack = s.earsBack
        p.earTurnLeft = s.earTurnLeft
        p.earTurnRight = s.earTurnRight
        p.lidLeft = s.lidLeft
        p.lidRight = s.lidRight
        let mount = seated.mount
        func local(_ move: Pose) -> Pose { Pose(q: move.q, t: move.t + move.q.act(mount) - mount) }
        p.chestMove = local(s.chestMove)
        p.hipsMove = local(s.hipsMove)
        let lastJoint = p.tail.count - 1
        for i in p.tail.indices {
            p.tail[i].sway = 1.5 * b.tailSway[i]
            p.tail[i].lift = i == lastJoint ? 0.6 * b.tailLift[i] : 0
        }
        seated.pose = p
        if let one, restBody == nil { return poseOne(one, like: p, dt) }
        // The seated splat only needs skinning while it shows.
        let body = restBody.flatMap { bodies[$0] }
        if (seatAmount > 0.5 || mixing != nil) && body == nil { seated.update(paced: isStill) }
        if let body { poseBody(body, like: p) }
    }

    /// Poses her one body like the seated splat, over whatever its clips hold: breath and lean as the standing body
    /// takes them, both being in the standing splat's model space; asleep the head barely turns and the lids are shut.
    private func poseOne(_ one: CatOneBody, like seat: CatRig.Posture, _ dt: Float) {
        var look = seat
        look.chestMove = standing.pose.chestMove
        look.hipsMove = standing.pose.hipsMove
        let asleep = rest == .sleep
        if asleep {
            look.lidLeft = 1
            look.lidRight = 1
        }
        one.inBed = bedHere
        advanceHold(one, dt)
        let alone = (hold?.share ?? 0) < 1
        one.update(dt, look: look, still: asleep ? 0.3 : 1, skinning: (seatAmount > 0.5 || mixing != nil) && alone,
                   paced: isStill, stride: oneOnFoot ? pawTravel(dt) : nil, turn: frame.yawRate)
        guard let hold, let rig = holdBody(hold.pose) else { return }
        if rig === seated {
            seated.update(paced: isStill)
        } else {
            poseBody(rig, like: seat)
        }
    }

    /// How far her paws carry her this frame, in model units, turning on the spot counting as the gait counts it;
    /// nil standing still, so the walk eases out.
    private func pawTravel(_ dt: Float) -> Float? {
        if one?.isTurning == true { return nil }
        let pace = max(simd_length(frame.velocity) / scale, abs(frame.yawRate) * Self.turnStride)
        guard pace > Self.stillPace else { return nil }
        return pace * dt
    }

    /// Model units her paws travel per radian she turns on the spot, as `Gait` steps for it.
    private static let turnStride: Float = 0.12
    /// Model units per second below which she is standing, not walking.
    private static let stillPace: Float = 1e-3

    /// From walking on her one body to the standing splat, for what only it does (a jump, a stretch, a crouch, a hop,
    /// a pat): once the walk has eased out, her one body has straightened out of its relaxed stand and the standing
    /// splat's paws are square, she stands in the rig's rest on both, and one replaces the other in a frame.
    private func leaveOneOnFoot() {
        // Without a standing splat drawn she stays on her one body, the move drawn on it as far as it goes.
        guard let one, one.walks, standing.entity != nil else { return }
        queuedOnFoot = false
        var waited: Float = 0
        add(until: { [unowned self] dt in
            guard oneOnFoot else { return true }
            // Straightening over the walk would stop her legs mid-step; she straightens once it has eased out.
            if !one.isWalking { one.squaresUp = true }
            waited += dt
            let settled = !one.isWalking && one.isSquare && gait.isSquare
            guard settled || waited >= Self.squareUpLimit else { return false }
            oneOnFoot = false
            posture = .stand
            swap(seated: false)
            return true
        })
    }

    /// Poses a lying splat like the seated one: head and ears do what they do sitting, asleep barely, lids shut in
    /// sleep, the tail only swaying; and settles it in with a short squash after the cut.
    private func poseBody(_ rig: CatRig, like seat: CatRig.Posture) {
        var p = rig.pose
        let still: Float = rest == .sleep ? 0.3 : 1
        p.headYaw = seat.headYaw * still
        p.headPitch = seat.headPitch * still
        p.headRoll = seat.headRoll * still
        p.earLeft = seat.earLeft
        p.earRight = seat.earRight
        p.earsBack = seat.earsBack
        p.earTurnLeft = seat.earTurnLeft
        p.earTurnRight = seat.earTurnRight
        p.lidLeft = rest == .sleep ? 1 : seat.lidLeft
        p.lidRight = rest == .sleep ? 1 : seat.lidRight
        for i in p.tail.indices where i < seat.tail.count { p.tail[i].sway = 0.5 * seat.tail[i].sway }
        rig.pose = p
        let squash = settleTime < 0.45 ? 0.1 * sin(settleTime / 0.45 * .pi) : 0
        rig.entity?.scale = [1 + squash / 2, 1 - squash, 1 + squash / 2]
        if seatAmount > 0.5 { rig.update(paced: isStill) }
    }

    /// Minus the acceleration of the tail's root over the last frames, in model units and axes.
    private func tailForce(_ dt: Float) -> SIMD3<Float> {
        guard let base = standing.tailJoints.first else { return .zero }
        let local = simd_quatf.y(yaw).act(standing.hipsPose.apply(base) * scale) + group.position
        tailTrack.append((local, dt))
        if tailTrack.count > 3 { tailTrack.removeFirst() }
        guard tailTrack.count == 3, dt > 0 else { return .zero }
        let (a, b, c) = (tailTrack[0], tailTrack[1], tailTrack[2])
        let v1 = (b.at - a.at) / b.dt
        let v2 = (c.at - b.at) / c.dt
        let force = simd_quatf.y(-yaw).act((v1 - v2) / ((b.dt + c.dt) / 2)) / scale
        // A cut in the motion (a teleport, a long hitch) is not a push.
        return simd_length(force) > 80 ? .zero : force
    }

    /// Breath, weight shifts and the chest turning after the head, laid over the body in model space about the seated
    /// spine; the seated skeleton takes the same moves, so the two heads stay on each other.
    private func settle(_ p: inout CatRig.Posture, _ dt: Float, _ r: Float) {
        let b = behavior.state
        // Asleep on her one body she breathes as slowly and deeply as the breath goes.
        let asleep: Float = one != nil && rest == .sleep ? 1 : 0
        breath.update(dt, drowse: max(behavior.drowse * r, asleep), effort: effort)
        let chestYaw = b.chestYaw * r
        // The head keeps looking where it did, the chest having turned under it.
        p.headYaw -= chestYaw
        let lean = Pose.about(floor, .x(-b.forward * r - self.lean.value) * .z(b.lean * r))
        p.chestMove = lean.under(Pose.about(spine, .y(chestYaw)))
        p.chestMove.t += breathChest * (breath.value + 1.8 * behavior.sigh)
        p.hipsMove = lean.under(Pose.about(spine, .y(0.3 * chestYaw)))
        p.hipsMove.t += breathHips * breath.value
    }

    /// The head rides the gait's bob, pitch and roll only as a slow average: it turns and shifts against them on the
    /// neck, so it holds its height and stays level, a little behind the body.
    private func steadyHead(_ p: inout CatRig.Posture, _ dt: Float, _ g: (y: Float, pitch: Float, roll: Float)) {
        let k = 1 - exp(-dt / headLag)
        steady.y += (g.y - steady.y) * k
        steady.pitch += (g.pitch - steady.pitch) * k
        steady.roll += (g.roll - steady.roll) * k
        let e = (y: steady.y - g.y, pitch: steady.pitch - g.pitch, roll: steady.roll - g.roll)
        // The neck moves with the body turning about the spine's middle, to first order.
        let d = standing.neck - standing.spineMid
        p.headPitch += e.pitch
        p.headRoll += e.roll
        p.headShift = [-e.roll * d.y, e.y - e.pitch * d.z, e.pitch * d.y]
    }

    // MARK: - Trips

    private func add(_ duration: Float, _ run: @escaping (Float) -> Void) {
        steps.append(Step(duration: duration, run: run))
    }

    private func add(until done: @escaping (Float) -> Bool, toward target: SIMD3<Float>? = nil, chase: Bool = false) {
        steps.append(Step(duration: .infinity, run: { _ in }, open: done, target: target, chase: chase))
    }

    /// A jump she turns to and sizes up from where she stands; a walk she steers into as she goes.
    private func leg(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ move: Waypoint.Move) {
        if move == .jump {
            turn(facing(to.x - from.x, to.z - from.z))
            let across = simd_distance(SIMD2(from.x, from.z), SIMD2(to.x, to.z))
            if to.y - from.y >= Self.tallRise, across <= Self.reachAcross { reachUp() }
            jump(from, to)
        } else {
            // Now and then, at a corner with a stretch behind her, she stops on her feet for a look at something
            // and goes on; never where she arrives, which has its own look about.
            if lively, pace.surveys, walked > 0.25, !paused, behavior.draw(0...1) < 0.35 {
                paused = true
                survey(atMost: 1.1)
            }
            walked += simd_distance(from, to)
            walk(from, to)
        }
    }

    /// Two quick pats with both fore paws, chest rising a little with each.
    private func pat() {
        if let one, plannedOnFoot, one.base(of: OneMove.pat) == CatOneBody.stand { return playOnOne(OneMove.pat) }
        leaveOneOnFoot()
        var up = Posture.stand
        up.pitch = 0.12
        up.lift = 0.006
        up.headPitch = 0.12
        up.fore = [0.03, -0.025]
        up.tail = [0.3, 0.15, 0]
        add(1.1) { [unowned self] u in
            keyframes([(0, .stand), (0.22, up), (0.42, .stand), (0.68, up), (0.9, .stand), (1.1, .stand)], u * 1.1)
        }
    }

    /// From the seated splat to the standing one crouched in its silhouette, then up; or up from a loaf.
    private func standUp() {
        if plannedOnFoot { return }
        if lying, one == nil {
            lying = false
            add(0.9) { [unowned self] u in posture = .blend(.loaf, .stand, ease(u)) }
            return
        }
        guard seatAmount > 0.5 else { return }
        if let one, one.canGo(to: CatOneBody.stand) { return riseOnOne(one) }
        // She gathers herself on the seated splat, and the standing one takes over at the bottom of it.
        add(0.3) { [unowned self] u in
            lean.goal = Posture.swapLean
            squash.goal = Self.swapSquash * smoothstep(u, 0.4, 1)
        }
        var time: Float?
        add { [unowned self] dt in
            guard let t = time else {
                time = dt
                swap(seated: false)
                squash.goal = 0
                lean.goal = 0
                change = Change(from: .sit, to: .stand, order: .rising, duration: pace.standUp)
                return false
            }
            time = t + dt
            // On her feet her head goes where she walks.
            if t + dt > 0.5 * pace.standUp { behavior.lose(.destination) }
            // Setting off on foot she takes her first steps while her rump is still coming up.
            let walksNext = steps.count > 1 && steps[1].target != nil
            return t + dt >= pace.standUp * (walksNext ? 0.6 : 1)
        }
    }

    /// Up on her one body by its clips; then she walks on it by its loop, or without one goes onto the standing
    /// splat, which rests in the same stance.
    private func riseOnOne(_ one: CatOneBody) {
        queuedOnFoot = one.walks
        var started = false
        add(until: { [unowned self] _ in
            if !started {
                started = true
                one.go(to: CatOneBody.stand)
            }
            lingering = true
            return !one.isPlaying
        })
        add(0.01) { [unowned self] _ in
            posture = .stand
            if one.walks {
                oneOnFoot = true
            } else {
                swap(seated: false)
            }
            behavior.lose(.destination)
        }
    }

    /// Down to sitting on her one body by its clips: from walking on it at once, or from the standing splat once it
    /// has squared up, cutting to her one body standing just so.
    private func sitOnOne(_ one: CatOneBody) {
        let onFoot = plannedOnFoot
        queuedOnFoot = false
        if onFoot {
            var started = false
            return add(until: { [unowned self] _ in
                if !started {
                    started = true
                    oneOnFoot = false
                    one.go(to: CatOneBody.home)
                }
                return !one.isPlaying && !one.isWalking
            })
        }
        var from: Posture?
        var waited: Float = 0
        add(until: { [unowned self] dt in
            let start = from ?? posture
            from = start
            waited += dt
            posture = .blend(start, .stand, ease(min(waited / Self.squareUpTime, 1)))
            return waited >= Self.squareUpTime && (gait.isSquare || waited >= Self.squareUpLimit)
        })
        var started = false
        add(until: { [unowned self] _ in
            if !started {
                started = true
                one.show(CatOneBody.stand)
                one.arriveSquare()
                swap(seated: true)
                one.go(to: CatOneBody.home)
            }
            return !one.isPlaying
        })
    }

    /// A front stretch before setting off: fore paws reach forward, chest goes down and rump up with the tail raised,
    /// held with a little shiver, then back up.
    private func stretch() {
        if let one, plannedOnFoot, one.base(of: CatAction.stretch.rawValue) == CatOneBody.stand {
            return playOnOne(CatAction.stretch.rawValue)
        }
        leaveOneOnFoot()
        var bow = Posture.stand
        bow.lift = -0.012
        bow.pitch = -0.25
        bow.bend = 0.05
        bow.headPitch = 0.25
        bow.fore = [0, -0.035]
        bow.tail = [0.35, 0.1, 0]
        let hold = Float.random(in: 0.5..<1.1)
        let length = 0.6 + hold + 0.5
        add(length) { [unowned self] u in
            let t = u * length
            keyframes([(0, .stand), (0.6, bow), (0.6 + hold, bow), (length, .stand)], t)
            if t > 0.6 && t < 0.6 + hold { posture.lift += 0.0015 * sin(t * 50) }
        }
    }

    /// From sitting down into a loaf on the standing splat.
    private func lieDown() {
        if let one {
            lying = true
            return one.go(to: NookiRestPose.loaf.rawValue)
        }
        add(0.05) { [unowned self] u in fade(1 - u) }
        add(1.4) { [unowned self] u in posture = .blend(.sit, .loaf, ease(u)) }
        add(0.01) { [unowned self] _ in lying = true }
    }

    private func getUp() {
        lying = false
        if let one { return one.go(to: rest.rawValue) }
        add(1) { [unowned self] u in posture = .blend(.loaf, .sit, ease(u)) }
        add(0.05) { [unowned self] u in fade(u) }
    }

    private func sitDown() {
        if let one, one.canGo(to: CatOneBody.home, from: CatOneBody.stand) { return sitOnOne(one) }
        var started = false
        add(pace.sitDown) { [unowned self] u in
            if !started {
                started = true
                change = Change(from: posture, to: .sit, order: .sitting, duration: pace.sitDown)
            }
            // Her rump meets the floor in a squash, and the seated splat takes over at the bottom of it.
            lean.goal = Posture.swapLean * smoothstep(u, 0.3, 0.8)
            squash.goal = Self.swapSquash * smoothstep(u, 0.82, 1)
            if u >= 1 {
                swap(seated: true)
                squash.goal = 0
                lean.goal = 0
            }
        }
    }

    /// Turns on the spot at her pace's rate, the head ahead of the body, with small steps unless the turn is slight.
    /// Standing on her one body, a large turn plays its turn clips instead, a quarter turn each, scaled to the angle.
    private func turn(_ target: Float) {
        planYaw = shortest(planYaw, target)
        var plan: (from: Float, to: Float, duration: Float, time: Float)?
        var byClip: ClipTurn?
        add { [unowned self] dt in
            if plan == nil, byClip == nil, let one, oneOnFoot {
                byClip = ClipTurn(from: (group.position, yaw), by: shortest(yaw, target) - yaw, one: one)
            }
            if var clipTurn = byClip, let one {
                let done = clipTurn.advance(dt, one: one, scale: scale)
                byClip = clipTurn
                group.position = clipTurn.at
                yaw = clipTurn.yaw
                lead = 0
                stepping = false
                return done
            }
            var p = plan ?? (yaw, shortest(yaw, target), 0, 0)
            let angle = abs(p.to - p.from)
            guard angle >= 0.01 else { return true }
            if plan == nil { p.duration = 0.15 + angle / pace.turnRate }
            p.time += dt
            plan = p
            let u = min(p.time / p.duration, 1)
            yaw = lerp(p.from, p.to, ease(u))
            lead = min(max(0.8 * (p.to - yaw), -0.45), 0.45)
            stepping = angle > 0.2
            return u >= 1
        }
    }

    /// Walks to `to`, steering: she looks where she is going before she turns, turns as she walks, slower the
    /// further she has to come round, rounds the corner into a next leg instead of stopping at it, and comes to a
    /// stop at the last one over about a stride. Her pace wanders a little as she goes.
    private func walk(_ from: SIMD3<Float>, _ to: SIMD3<Float>, chase: Bool = false) {
        let length = simd_distance(SIMD2(from.x, from.z), SIMD2(to.x, to.z))
        guard simd_distance(from, to) > 0 else { return }
        planYaw = facing(to.x - from.x, to.z - from.z)
        var looked: Float?
        var time: Float = 0
        // The side she comes round to, and how far she has come, once she sets off from standing on the floor.
        var side: (sweep: Float, turned: Float)?
        var spin: Spin?
        var byClip: ClipTurn?
        add(until: { [unowned self] dt in
            let here = group.position
            let ahead = SIMD2(to.x - here.x, to.z - here.z)
            let left = simd_length(ahead)
            let next = steps.count > 1 ? steps[1].target : nil
            time += dt
            // A walk that cannot end (she was moved, or the numbers went wrong) ends where it was going.
            guard length > 1e-4, time < 6 + 4 * length / pace.walkSpeed else {
                group.position = to
                travel = (0, Glide(value: 0))
                return true
            }
            if next != nil, left < Self.cornerCut { return true }
            let heading = left > 0.012 ? facing(ahead.x, ahead.y) : yaw
            let setting = looked == nil && travel.speed < 1e-3
            let planned = setting ? setOff(toward: to) : nil
            // On her one body she comes round on the spot by its turn clips and walks off straight, unless she has to
            // step clear of a piece first.
            let inPlace = planned.map { $0.way == .asSheWalks || $0.way == .onTheSpot(shift: .zero) } ?? true
            if setting, inPlace, let one, oneOnFoot {
                let sweep = planned.map { Float($0.sweep) } ?? shortest(yaw, heading) - yaw
                byClip = ClipTurn(from: (here, yaw), by: sweep, one: one)
            }
            if let turn = planned {
                switch turn.way {
                case _ where byClip != nil:
                    break
                case .asSheWalks:
                    side = (Float(turn.sweep), 0)
                case .onTheSpot(let shift):
                    // She comes round on the spot and walks off facing the way, with no side left to hold.
                    spin = Spin(from: (here, yaw), shift: SIMD3(Float(shift.x), 0, Float(shift.z)),
                                sweep: Float(turn.sweep), pace: pace)
                }
            }
            var error = shortest(yaw, heading) - yaw
            if let side {
                error = Float(CatTurn.held(Double(error), sweep: Double(side.sweep), turned: Double(side.turned)))
            }
            lead = min(max(0.7 * error, -0.45), 0.45)
            gaze = -0.15
            // From standing, facing well away from where she is going, her head goes there first.
            if looked == nil { looked = !chase && travel.speed < 1e-3 && abs(error) > 0.5 ? 0 : 1 }
            if let l = looked, l < 0.28 {
                looked = l + dt
                return false
            }
            if var clipTurn = byClip, let one {
                let done = clipTurn.advance(dt, one: one, scale: scale)
                byClip = done ? nil : clipTurn
                group.position = clipTurn.at
                yaw = clipTurn.yaw
                lead = 0
                stepping = false
                return false
            }
            stepping = true
            if var s = spin {
                let pose = s.advance(dt)
                group.position = pose.at
                yaw = pose.yaw
                lead = min(max(0.8 * (s.to - yaw), -0.45), 0.45)
                spin = s.done ? nil : s
                return false
            }

            // Chasing she runs while there is far to go, and is back at a walk a stride or two from the end.
            let rest = chase ? left + self.steps.dropFirst().reduce(0) { $0 + ($1.chase ? 0.1 : 0) } : 0
            let hurry = lerp(1, Self.dash, smoothstep(rest, 0.08, 0.3))
            let cruise = pace.walkSpeed * hurry * (1 + 0.08 * noise(self.time * 0.35, 21))
            let facingIt = max(cos(error), 0)
            var goal = cruise * (0.2 + 0.8 * facingIt * facingIt)
            // No faster than lets her come round to the point at her turning rate.
            goal = min(goal, pace.turnRate * left / max(2 * abs(sin(error)), 0.2))
            let gain = pace.walkSpeed * hurry / pace.rampTime
            if let next {
                // Into a corner she slows by how sharp it is.
                let after = shortest(heading, facing(next.x - to.x, next.z - to.z)) - heading
                let through = cruise * (0.3 + 0.7 * pow(max(cos(after / 2), 0), 2))
                goal = min(goal, sqrt(through * through + 2 * gain * max(left - Self.cornerCut, 0)))
            } else {
                // Never so slow that she creeps up on the point without reaching it.
                goal = max(min(goal, sqrt(2 * gain * left)), 0.015)
            }
            travel.speed += min(max(goal - travel.speed, -2 * gain * dt), gain * dt)
            let turnGoal = min(max(3.5 * error, -pace.turnRate), pace.turnRate)
            travel.turn.follow(turnGoal, rate: 11, dt)
            yaw += travel.turn.value * dt
            side?.turned += travel.turn.value * dt

            let stride = travel.speed * dt
            guard next != nil || stride < left else {
                group.position = to
                travel = (0, Glide(value: 0))
                return true
            }
            // Over the last centimetre she goes straight for the point, so she ends on it.
            let along = left > 0.012 ? SIMD2(-sin(yaw), -cos(yaw)) : ahead / left
            var at = here + SIMD3(along.x, 0, along.y) * stride
            at.y = to.y + (from.y - to.y) * min(simd_distance(SIMD2(at.x, at.z), SIMD2(to.x, to.z)) / length, 1)
            group.position = at
            return false
        }, toward: to, chase: chase)
    }

    // Her body round her on the floor, in room units, for the turn she sets off with (CatTurn).
    private var outline: [Occupancy.Point] { CatTurn.outline(scale: Double(scale)) }

    /// How she comes round to walk to `to` from standing on the floor, so that no part of her passes through what
    /// stands there; nil off the floor or with no floor plan, where she steers round as the walk has it.
    private func setOff(toward to: SIMD3<Float>) -> CatTurn? {
        let here = group.position
        guard let avoid, here.y < floorTop, to.y < floorTop else { return nil }
        let speeds = CatTurn.Pace(walkSpeed: Double(pace.walkSpeed), rampTime: Double(pace.rampTime),
                                  turnRate: Double(pace.turnRate))
        return avoid.turn(at: (Double(here.x), Double(here.z)), from: Double(yaw),
                          toward: (Double(to.x), Double(to.z)), outline: outline, pace: speeds)
    }

    /// A turn on the spot on her one body by its turn clips: a quarter turn each, as many as come nearest the angle,
    /// each scaled to its share. Each clip carries her round about her middle; she is set where it takes her.
    private struct ClipTurn {
        private var from: (at: SIMD3<Float>, yaw: Float)
        private let piece: Float
        private var left: Int
        private(set) var at: SIMD3<Float>
        private(set) var yaw: Float

        /// Nil where the body has no clip for it or the turn is small enough to step round.
        init?(from: (at: SIMD3<Float>, yaw: Float), by angle: Float, one: CatOneBody) {
            guard one.canTurn(by: angle) else { return nil }
            let pieces = max(Int((abs(angle) / (.pi / 2)).rounded()), 1)
            self.from = from
            piece = angle / Float(pieces)
            left = pieces
            (at, yaw) = from
        }

        /// Moves her on by `dt`; true once the last clip has ended.
        mutating func advance(_ dt: Float, one: CatOneBody, scale: Float) -> Bool {
            if !one.isTurning, one.startTurn(by: piece) == nil { return true }
            guard let carry = one.advanceTurn(dt) else { return true }
            at = from.at + simd_quatf.y(from.yaw).act(carry.motion.t * scale)
            yaw = from.yaw + carry.yaw
            guard carry.done else { return false }
            from = (at, yaw)
            left -= 1
            return left == 0
        }
    }

    /// A step away without turning and then a turn on the spot, before she walks off facing the way: where she
    /// stands too near a piece to come round as she walks.
    private struct Spin {
        let from: (at: SIMD3<Float>, yaw: Float)
        let shift: SIMD3<Float>
        let to: Float
        let stepTime: Float
        let turnTime: Float
        var time: Float = 0

        init(from: (at: SIMD3<Float>, yaw: Float), shift: SIMD3<Float>, sweep: Float, pace: CatPace) {
            self.from = from
            self.shift = shift
            to = from.yaw + sweep
            // A shuffle at half her walking speed, and the turn as `turn(_:)` paces it.
            stepTime = simd_length(shift) / (0.5 * pace.walkSpeed)
            turnTime = 0.15 + abs(sweep) / pace.turnRate
        }

        var done: Bool { time >= stepTime + turnTime }

        mutating func advance(_ dt: Float) -> (at: SIMD3<Float>, yaw: Float) {
            time += dt
            let stepped = stepTime > 0 ? min(time / stepTime, 1) : 1
            let turned = min(max(time - stepTime, 0) / turnTime, 1)
            return (from.at + shift * ease(stepped), lerp(from.yaw, to, ease(turned)))
        }
    }

    /// Blends the posture along `keys`, (seconds, posture) in order, at `t` seconds.
    private func keyframes(_ keys: [(Float, Posture)], _ t: Float) {
        var i = 1
        while i < keys.count - 1 && t > keys[i].0 { i += 1 }
        let (t0, from) = keys[i - 1], (t1, to) = keys[i]
        posture = .blend(from, to, ease(min(max((t - t0) / (t1 - t0), 0), 1)))
    }

    /// Her one body's clip for a jump from `from` to `to`: down where she lands well below, a pounce across the floor
    /// where she has one, else up.
    private func jumpClip(_ one: CatOneBody, _ from: SIMD3<Float>, _ to: SIMD3<Float>) -> String? {
        let rise = to.y - from.y
        let level = abs(rise) <= Self.jumpDownDrop
        let pounce = CatAction.pounce.rawValue
        let clip = if rise < -Self.jumpDownDrop {
            CatAction.jumpDown.rawValue
        } else if level, one.base(of: pounce) == CatOneBody.stand {
            pounce
        } else {
            CatAction.jumpUp.rawValue
        }
        return one.base(of: clip) == CatOneBody.stand ? clip : nil
    }

    /// Model units forward a hop takes her: the pounce clip's own reach.
    private static let hopReach: Float = 0.14
    /// Model units from her origin to her nose, standing.
    private static let noseReach: Float = 0.175

    /// Where a hop from `from` lands: her reach ahead, or where she is when a piece stands anywhere her nose would pass
    /// over on the way. Facing a piece at a spot she hopped into it and sat down there, inside it.
    private func hopLanding(from: SIMD3<Float>) -> SIMD3<Float> {
        let forward = simd_quatf.y(yaw).act([0, 0, -scale])
        let landing = from + forward * Self.hopReach
        guard let avoid else { return landing }
        let samples = 4
        for k in 1...samples {
            let nose = from + forward * (Self.hopReach * Float(k) / Float(samples) + Self.noseReach)
            if avoid.isSolid(at: (Double(nose.x), Double(nose.z))) { return from }
        }
        return landing
    }

    /// Room units below her a landing has to be for her to jump down to it, nose first.
    private static let jumpDownDrop: Float = 0.03

    /// A jump by her one body's clip, which gathers, springs and lands in place: between its takeoff and its landing
    /// (`CatClipInfo.jumpAir`) she is carried along the arc from `from` to `to`.
    private func jumpOnOne(_ one: CatOneBody, _ clip: String, _ from: SIMD3<Float>, _ to: SIMD3<Float>, length: Float) {
        let air = Float(CatClipInfo.jumpAir.lowerBound)...Float(CatClipInfo.jumpAir.upperBound)
        let arc = 0.03 + 0.4 * max(0, to.y - from.y)
        let up = to.y > from.y
        var started = false
        add(length) { [unowned self] u in
            if !started {
                started = true
                one.perform(clip)
            }
            let s = min(max((u - air.lowerBound) / (air.upperBound - air.lowerBound), 0), 1)
            free = s > 0 && s < 1
            var at = simd_mix(from, to, SIMD3(repeating: s))
            // Down, she leaves the edge level and falls from there, as `jump` does.
            let drop = up ? s : s * s
            at.y = from.y + (to.y - from.y) * drop + 4 * arc * s * (1 - s)
            group.position = at
            guard free else { return }
            let edge = Self.overEdge
            let over = min(max((s - edge.lowerBound) / (edge.upperBound - edge.lowerBound), 0), 1)
            flightGround = from.y + (to.y - from.y) * over * over * (3 - 2 * over)
        }
    }

    /// The share of a jump's flight over which the surface beneath her changes from the one she leaves to the one
    /// she lands on: she clears the edge between them about two thirds of the way.
    private static let overEdge: ClosedRange<Float> = 0.45...0.75

    /// A cat's jump: she sizes it up and gathers her weight back over her hind legs, wiggles her rump treading with her
    /// hind paws, goes still, springs off her hind legs with the fore paws already up, reaches forward in the air, lands
    /// on her fore paws first, lets the hind paws follow, and lets both sets of legs take the weight before standing up.
    private func jump(_ from: SIMD3<Float>, _ to: SIMD3<Float>) {
        if let one, plannedOnFoot, let clip = jumpClip(one, from, to), let length = one.length(of: clip) {
            return jumpOnOne(one, clip, from, to, length: length)
        }
        let rise = (to.y - from.y) / scale
        let up: Float = rise > 0 ? 1 : 0
        let reach = simd_distance(from, to) / scale
        let air = (0.28 + 0.6 * sqrt(reach)) * pace.flight
        // Room units above the straight line from takeoff to landing.
        let arc = 0.03 + 0.4 * max(0, to.y - from.y)
        let aim = min(max(atan2(rise, hypot(to.x - from.x, to.z - from.z) / scale), -0.6), 0.6)
        func key(_ change: (inout Posture) -> Void) -> Posture {
            var p = Posture.stand
            change(&p)
            return p
        }

        let wiggleTime = Float.random(in: pace.wiggle)
        let gather = key {
            $0.lift = -0.022; $0.back = 0.008; $0.pitch = lerp(-0.1, 0.08, up); $0.bend = 0.05; $0.headPitch = aim * 0.9
            $0.tail = [-0.3, -0.1, 0.1]
        }
        var coil = gather
        coil.lift = -0.032
        coil.back = 0.012
        let gatherTime = pace.gather
        let wiggleRate = pace.wiggleRate
        let prepare = gatherTime + wiggleTime + pace.poise
        leaveOneOnFoot()
        add(prepare) { [unowned self] u in
            let t = u * prepare
            group.position = from
            keyframes([(0, .stand), (gatherTime, gather), (gatherTime + wiggleTime, coil)], t)
            // The rump sways side to side, the hind paws treading in turn, then she goes still.
            let w = min(max((t - gatherTime) / wiggleTime, 0), 1)
            let sway = sin(w * .pi) * sin((t - gatherTime) * .pi * 2 * wiggleRate)
            wiggle = 0.12 * sway
            tread = [0.005 * max(0, sway), 0.005 * max(0, -sway)]
            posture.tail[2] += 0.3 * sway
        }

        let launch = key {
            $0.lift = 0.015; $0.back = -0.022; $0.pitch = lerp(0.05, 0.4, up); $0.bend = -0.1; $0.headPitch = aim * 0.5
            $0.fore = [0.03, -0.035]; $0.tail = [0.1, 0, 0]
        }
        add(0.14) { [unowned self] u in
            group.position = from
            free = true
            wiggle = 0
            tread = .zero
            posture = .blend(coil, launch, ease(u))
        }

        let flight = key {
            $0.back = -0.02; $0.pitch = lerp(-0.25, 0.2, up); $0.bend = -0.12; $0.headPitch = aim * 0.3
            $0.fore = [0.02, -0.04]; $0.hind = [0.025, 0.035]; $0.tail = [0.2, 0.1, 0]
        }
        let reachDown = key {
            $0.back = -0.008; $0.pitch = lerp(-0.3, -0.02, up); $0.bend = 0.05; $0.headPitch = lerp(0.15, -0.1, up)
            $0.fore = [0, -0.03]; $0.hind = [0.035, 0]; $0.tail = [0.15, 0.1, 0]
        }
        var contact = reachDown
        contact.fore = [0, -0.02]
        add(air) { [unowned self] u in
            free = true
            var at = simd_mix(from, to, SIMD3(repeating: u))
            // Down, she leaves the edge level and falls from there, so her hind legs are past the edge before she
            // drops; along the straight line they would sink through it.
            let drop = up > 0 ? u : u * u
            at.y = from.y + (to.y - from.y) * drop + 4 * arc * u * (1 - u)
            group.position = at
            let edge = Self.overEdge
            let over = min(max((u - edge.lowerBound) / (edge.upperBound - edge.lowerBound), 0), 1)
            flightGround = from.y + (to.y - from.y) * over * over * (3 - 2 * over)
            keyframes([(0, launch), (0.3, flight), (0.75, reachDown), (1, contact)], u)
        }

        // The fore legs fold under the landing, then the hind paws come down and fold in turn; the head stays level.
        let forward = key {
            $0.lift = -0.02; $0.back = -0.012; $0.pitch = -0.18; $0.bend = 0.08; $0.headPitch = 0.13
            $0.fore = [0, -0.01]; $0.hind = [0.03, 0]; $0.tail = [0.1, 0.05, 0]
        }
        let settle = key { $0.lift = -0.028; $0.back = -0.004; $0.pitch = -0.03; $0.bend = 0.04; $0.headPitch = 0.02 }
        add(0.55 * pace.flight) { [unowned self] u in
            group.position = to
            free = true
            keyframes([(0, contact), (0.1, forward), (0.24, settle), (0.55, .stand)], u * 0.55)
        }
        returnOneOnFoot()
    }

    /// Back from the standing splat to her one body on foot once a move only the splat has (a jump) is over and its
    /// paws are square: her one body takes over in a frame, in the splat's stance, the rig's rest, and relaxes out of
    /// it. The turns and steps after it are her one body's clips; on the splat's own gait her paws slide as she turns.
    private func returnOneOnFoot() {
        guard let one, one.walks, standing.entity != nil else { return }
        queuedOnFoot = true
        var waited: Float = 0
        add(until: { [unowned self] dt in
            waited += dt
            guard gait.isSquare || waited >= Self.squareUpLimit else { return false }
            one.show(CatOneBody.stand)
            one.arriveSquare()
            swap(seated: true)
            oneOnFoot = true
            return true
        })
    }
}
