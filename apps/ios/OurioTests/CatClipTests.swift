import Design
import Foundation
import simd
import Testing
@testable import Billet

struct CatClipTests {
    private static let bones = ["hips", "chest", "head"]
    /// Standing, no bone turns more than 40° from the rig's rest (cos 20°): her elbows give the most, about 31°.
    private static let relaxedStandCosine: Float = 0.94
    /// Standing, the bend in her knees weighs the sit's hip-fold shape at most this much (it is 0.06, under 0.6 mm of
    /// its 9 mm), so the standing body keeps its own hips.
    private static let relaxedStandFold: Float = 0.1

    /// A clip turning the head about x from `a` to `b` radians, with the hips lowered by `drop` at its end.
    private static func clip(_ from: String, _ to: String, frames: Int = 11, a: Float = 0, b: Float = 1,
                             drop: Float = 0) throws -> BoundClip {
        try BoundClip(raw(from, to, frames: frames, a: a, b: b, drop: drop), bones: bones)
    }

    private static func raw(_ from: String, _ to: String, frames: Int = 11, a: Float = 0, b: Float = 1,
                            drop: Float = 0) throws -> CatClip {
        let json = """
        {"fps": 10, "from": "\(from)", "to": "\(to)", "bones": ["head", "hips"],
         "frames": [\((0..<frames).map { i in
            let u = Float(i) / Float(frames - 1)
            let q = simd_quatf(angle: a + (b - a) * u, axis: [1, 0, 0])
            let head = "[\(q.imag.x), \(q.imag.y), \(q.imag.z), \(q.real)]"
            return "{\"root\": [0, \(-drop * u), 0], \"rotations\": [\(head), [0, 0, 0, 1]]}"
        }.joined(separator: ","))]}
        """
        return try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
    }

    private static func headAngle(_ pose: SkeletonPose) -> Float {
        2 * atan2(pose.bones[2].q.imag.x, pose.bones[2].q.real)
    }

    @Test func aClipHoldsItsEndsAndInterpolatesBetweenFrames() throws {
        let clip = try Self.clip("sit", "loaf", drop: 0.05)
        #expect(clip.duration == 1)
        #expect(abs(Self.headAngle(clip.sample(-1))) < 1e-5)
        #expect(abs(Self.headAngle(clip.sample(5)) - 1) < 1e-5)
        #expect(abs(Self.headAngle(clip.sample(0.55)) - 0.55) < 1e-4)
        #expect(abs(clip.sample(1).root.t.y + 0.05) < 1e-6)
        // Bones the clip leaves out rest.
        #expect(clip.sample(0.5).bones[1].q.real == 1)
    }

    @Test func bonesTheRigLacksAreRefused() throws {
        let json = #"{"fps": 30, "from": "sit", "to": "loaf", "bones": ["wing"], "#
            + #""frames": [{"rotations": [[0,0,0,1]]}]}"#
        let decoded = try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
        #expect(throws: CatClip.Failure.self) { try BoundClip(decoded, bones: Self.bones) }
    }

    @Test func aRouteGoesByClipsPlayedForwardBeforeOnePlayedBackward() throws {
        let library = ClipLibrary(clips: [try Self.clip("sit", "loaf"), try Self.clip("loaf", "stand"),
                                          try Self.clip("stand", "sit")])
        #expect(library.route(from: "loaf", to: "sit")?.map(\.end) == ["stand", "sit"])
        #expect(library.route(from: "loaf", to: "sit")?.map(\.reversed) == [false, false])
    }

    @Test func aSegmentMadeApartFromTheOneBeforeBlendsInWhereOneMadeToFollowItDoesNot() throws {
        let down = try Self.clip("stand", "sit", a: 0, b: 0.5)
        let step: Float = 0.01
        func played(after next: BoundClip, seconds: Float) -> Float {
            var player = ClipPlayer(down.frames[0])
            player.play([ClipSegment(clip: down, reversed: false), ClipSegment(clip: next, reversed: false)])
            for _ in 0..<Int(((down.duration + seconds) / step).rounded()) { player.advance(step) }
            return Self.headAngle(player.current)
        }
        // Just past the seam it is still near where the first clip ended (0.5), not at the second's start (0.8).
        let apart = try Self.clip("sit", "loaf", a: 0.8, b: 1)
        #expect(played(after: apart, seconds: 0.02) < 0.6)
        // A clip that starts where the first ended is followed at once.
        let follows = try Self.clip("sit", "loaf", a: 0.5, b: 1)
        #expect(abs(played(after: follows, seconds: 0.1) - Self.headAngle(follows.sample(0.1))) < 1e-3)
    }

    @Test func aRouteTakesTheFewestClipsPlayingOneBackwardWhereNoneGoesForward() throws {
        let library = ClipLibrary(clips: [try Self.clip("sit", "loaf"), try Self.clip("loaf", "sleep")])
        #expect(library.route(from: "sit", to: "sit")?.isEmpty == true)
        #expect(library.route(from: "sit", to: "loaf")?.map(\.reversed) == [false])
        #expect(library.route(from: "loaf", to: "sit")?.map(\.reversed) == [true])
        let toSleep = try #require(library.route(from: "sit", to: "sleep"))
        #expect(toSleep.map(\.end) == ["loaf", "sleep"])
        #expect(library.route(from: "sit", to: "stand") == nil)
    }

    @Test func aClipMadeForAWayIsPreferredToPlayingItsOppositeBackward() throws {
        let library = ClipLibrary(clips: [try Self.clip("sit", "loaf"), try Self.clip("loaf", "sit", a: 1, b: 0)])
        #expect(library.route(from: "loaf", to: "sit")?.map(\.reversed) == [false])
    }

    @Test func aPoseIsHeldWhereAClipEndsInIt() throws {
        let library = ClipLibrary(clips: [try Self.clip("sit", "loaf", a: 0.2, b: 0.8)])
        #expect(abs(Self.headAngle(try #require(library.pose("loaf"))) - 0.8) < 1e-5)
        #expect(abs(Self.headAngle(try #require(library.pose("sit"))) - 0.2) < 1e-5)
        #expect(library.pose("sleep") == nil)
    }

    @Test func thePlayerBlendsIntoAClipThenFollowsItAndHoldsItsEnd() throws {
        let clip = try Self.clip("sit", "loaf", a: 0.5, b: 1)
        var player = ClipPlayer(SkeletonPose(bones: Self.bones.count))
        player.play([ClipSegment(clip: clip, reversed: false)])
        #expect(player.isPlaying)
        player.advance(ClipPlayer.blendTime / 2)
        let halfway = Self.headAngle(player.current)
        // Halfway through the blend it is between where it was (0) and where the clip is.
        #expect(halfway > 0.1 && halfway < 0.5)
        player.advance(ClipPlayer.blendTime)
        #expect(abs(Self.headAngle(player.current) - Self.headAngle(clip.sample(1.5 * ClipPlayer.blendTime))) < 1e-4)
        player.advance(2)
        #expect(!player.isPlaying)
        #expect(abs(Self.headAngle(player.current) - 1) < 1e-5)
    }

    @Test func playedBackwardAClipEndsWhereItStarted() throws {
        let clip = try Self.clip("sit", "loaf", a: 0.5, b: 1)
        var player = ClipPlayer(try #require(ClipLibrary(clips: [clip]).pose("loaf")))
        player.play([ClipSegment(clip: clip, reversed: true)])
        for _ in 0..<30 { player.advance(0.1) }
        #expect(abs(Self.headAngle(player.current) - 0.5) < 1e-5)
    }

    @Test func turningBackMidClipPlaysItBackwardFromWhereItIs() throws {
        let clip = try Self.clip("sit", "loaf", a: 0, b: 1)
        var player = ClipPlayer(clip.frames[0])
        player.play([ClipSegment(clip: clip, reversed: false)])
        for _ in 0..<6 { player.advance(0.1) }
        let before = Self.headAngle(player.current)
        player.turnBack(then: [])
        player.advance(0.01)
        // No jump either way: a hundredth of a second back along the clip.
        #expect(abs(Self.headAngle(player.current) - before) < 0.05)
        #expect(Self.headAngle(player.current) < before)
        for _ in 0..<20 { player.advance(0.1) }
        #expect(abs(Self.headAngle(player.current)) < 1e-5)
    }

    private static func standingBody(_ clips: [CatClip]) throws -> CatOneBody {
        let rig = try CatRig.Files(named: "MochiStanding", drawn: false, in: .main)
        return try CatOneBody(CatOneBody.Files(body: rig, clips: clips))
    }

    @Test func sheKeepsABodyPerPoseUnlessLabsTurnsHerOneBodyOn() {
        let defaults = UserDefaults.standard
        defer { defaults.removeObject(forKey: AppSettings.oneBodyKey) }
        defaults.removeObject(forKey: AppSettings.oneBodyKey)
        #expect(!AppSettings.oneBody)
        defaults.set(true, forKey: AppSettings.oneBodyKey)
        #expect(AppSettings.oneBody)
    }

    @Test func aBodyWithNoSittingPoseIsRefusedSoTheOldBodiesStay() throws {
        #expect(throws: CatOneBody.Failure.self) { try Self.standingBody([try Self.raw("loaf", "sleep")]) }
    }

    @Test func aBodyAskedBackMidWayTurnsBackAndEndsWhereItStarted() throws {
        let body = try Self.standingBody([try Self.raw("sit", "loaf")])
        body.go(to: "loaf")
        body.update(0.3, look: Self.still, skinning: false)
        body.go(to: "sit")
        #expect(body.shown == "sit")
        body.update(0.1, look: Self.still, skinning: false)
        #expect(body.isPlaying)
        body.update(1, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
    }

    private static let still = CatRig.Posture(tail: [], feet: [])

    @Test func standingIsReachedOnlyWhereAClipGoesThereAndCanBeShownAtOnce() throws {
        let lying = try Self.standingBody([try Self.raw("sit", "loaf")])
        #expect(!lying.canGo(to: CatOneBody.stand))
        let both = try Self.standingBody([try Self.raw("sit", "loaf"), try Self.raw("sit", "stand", a: 0, b: 0.5)])
        #expect(both.canGo(to: CatOneBody.stand))
        #expect(both.canGo(to: CatOneBody.home, from: CatOneBody.stand))
        both.show(CatOneBody.stand)
        #expect(both.shown == CatOneBody.stand)
        #expect(!both.isPlaying)
    }

    @Test func sheIsOnHerFeetFromTheMomentSheRisesUntilSheHasSatBackDown() throws {
        let body = try Self.standingBody([try Self.raw("sit", "loaf"), try Self.raw("sit", "stand", a: 0, b: 0.5)])
        #expect(!body.isOnFeet)
        body.go(to: CatOneBody.stand)
        #expect(body.isOnFeet)
        body.update(2, look: Self.still, skinning: false)
        #expect(body.isOnFeet)
        body.go(to: CatOneBody.home)
        body.update(0.1, look: Self.still, skinning: false)
        #expect(body.isOnFeet)
        body.update(2, look: Self.still, skinning: false)
        #expect(!body.isOnFeet)
        // Lying down from sitting her seat carries her throughout.
        body.go(to: "loaf")
        body.update(0.1, look: Self.still, skinning: false)
        #expect(body.isPlaying)
        #expect(!body.isOnFeet)
    }

    @Test func theShippedOneBodySitsStandsWalksAndLiesByItsOwnClipsPlayedForward() throws {
        let rig = try CatRig.Files(named: "MochiOne", drawn: false, in: .main)
        let body = try CatOneBody(CatOneBody.Files(body: rig, clips: try CatClip.all(of: "MochiOne", in: .main)))
        let forward = { (from: String, to: String) in body.library.route(from: from, to: to)?.map(\.reversed) }
        #expect(forward(CatOneBody.home, CatOneBody.stand) == [false])
        #expect(forward(CatOneBody.stand, CatOneBody.home) == [false])
        #expect(forward(CatOneBody.home, "loaf") == [false])
        #expect(forward("loaf", CatOneBody.stand) == [false])
        #expect(forward("loaf", CatOneBody.home) == [false, false])
        #expect(forward(CatOneBody.stand, "loaf") == [false, false])
        // She sleeps from her loaf, and wakes back into it.
        #expect(forward("loaf", "sleep") == [false])
        #expect(forward(CatOneBody.home, "sleep") == [false, false])
        #expect(forward("sleep", CatOneBody.stand) == [false, false])
        // Standing she is close to the rig's rest, the stance the standing body walks in: her body a little lower
        // between bent legs, her head a little lower (mochi-base stand_relax.py).
        let standing = try #require(body.library.pose(CatOneBody.stand))
        #expect(standing.bones.allSatisfy { abs($0.q.real) > Self.relaxedStandCosine && simd_length($0.t) < 0.02 })
        #expect(body.walks)
        // She jumps on this body, from her stand and back to it, in place: the room carries her through the air.
        for jump in ["jumpUp", "jumpDown"] {
            #expect(body.base(of: jump) == CatOneBody.stand)
            #expect(body.length(of: jump).map { $0 > 1 } == true)
        }
        // Her stretch and her tricks too, each from her stand and back: the standing splat is never needed.
        for move in ["stretch", "pounce", "pat", "bow"] {
            #expect(body.base(of: move) == CatOneBody.stand, "\(move)")
            #expect(body.length(of: move).map { $0 > 1 && $0 < 3 } == true, "\(move)")
        }
        #expect(body.standsAlone)
        #expect(body.library.clips.allSatisfy { $0.speed == nil && $0.turn == nil && $0.bend == nil && $0.action == nil })
        body.show(CatOneBody.stand)
        #expect(!body.canTurn(by: .pi / 2))
    }

    @Test func theShippedCorrectivesWeighTheHipFoldInHerSitAndSphinxAndNotStanding() throws {
        let files = try CatRig.Files(named: "MochiOne", drawn: true, in: .main)
        let binding = try #require(files.binding)
        let correctives = try #require(binding.correctives)
        #expect(correctives.shapes.count == 4)
        #expect(correctives.offsets.count == 4 * correctives.shapes.count * binding.vertexCount)
        let names = files.rig.bones.map(\.name)
        let clips = try CatClip.all(of: "MochiOne", in: .main).map { try BoundClip($0, bones: names) }
        func weights(_ pose: SkeletonPose) -> [Float] {
            correctives.weights { name in names.firstIndex(of: name).map { pose.bones[$0].q } }
        }
        let library = ClipLibrary(clips: clips.filter { $0.speed == nil })
        let standing = weights(try #require(library.pose(CatOneBody.stand)))
        #expect(standing.allSatisfy { $0 < Self.relaxedStandFold })
        // Sitting, each side's sit shape carries nearly all of its side (mochi-base corrective.py's weights).
        let sitting = weights(try #require(library.pose(CatOneBody.home)))
        #expect(sitting.max()! > 0.9)
        #expect(sitting.reduce(0, +) < 2 + 1e-4)
    }

    @Test func standingStillTheShippedOneBodyShiftsHerWeightAndStraightensForTheStandingSplat() throws {
        let rig = try CatRig.Files(named: "MochiOne", drawn: false, in: .main)
        let body = try CatOneBody(CatOneBody.Files(body: rig, clips: try CatClip.all(of: "MochiOne", in: .main)))
        func inRest() -> Bool { body.bones.allSatisfy { abs($0.q.real) > 0.9999 && simd_length($0.t) < 1e-4 } }
        body.show(CatOneBody.stand)
        body.update(1 / 30, look: Self.still)
        let first = body.bones
        body.update(1.5, look: Self.still)
        // Her weight moves while she stands still, and that loop doesn't count as playing: she is free to go.
        #expect(!body.isPlaying)
        #expect(zip(first, body.bones).contains { simd_distance($0.t, $1.t) > 1e-3 })
        #expect(!inRest())
        // For a cut to the standing splat she straightens into its stance, the rig's rest.
        body.squaresUp = true
        body.update(CatOneBody.squareTime, look: Self.still)
        #expect(body.isSquare)
        #expect(inRest())
        // Cut back from it, she starts in that stance and relaxes out of it.
        body.arriveSquare()
        body.update(1 / 30, look: Self.still)
        #expect(!body.isSquare)
        body.update(CatOneBody.squareTime, look: Self.still)
        #expect(!inRest())
    }

    @Test func inTheDonutHerTailLiesOnTheRingAndMovesFromOnePlaceToTheNextAsAClipPlays() throws {
        let files = try CatOneBody.Files(named: "MochiOne", drawn: false)
        let tails = try #require(files.bedTails)
        #expect(Set(tails.beds.keys) == ["base-donutbed", "catbed"])
        let donut = try #require(tails.beds["base-donutbed"])
        #expect(Set(donut.keys.filter { !$0.contains(">") }) == [CatOneBody.home, "loaf", "sleep"])
        // Each way by seven places along it, evenly spaced (mochi-base bed_tail.py `WAY_SHARES`).
        let ways = ["sit>loaf", "loaf>sleep", "sleep>loaf"].flatMap { way in (1...7).map { "\(way)#\($0)" } }
        #expect(Set(donut.keys.filter { $0.contains(">") }) == Set(ways))
        // The cat bed's loaf keeps the clip's tail (mochi-base bed_tail.py).
        #expect(Set(try #require(tails.beds["catbed"]).keys) == [CatOneBody.home, "sleep"])
        let root = try #require(files.body.rig.bones.firstIndex { $0.name == tails.bones[0] })
        let body = try CatOneBody(files)
        func degrees(_ a: Pose, _ b: Pose) -> Float { 2 * acos(min(1, abs(simd_dot(a.q.vector, b.q.vector)))) * 180 / .pi }
        body.show(CatOneBody.home)
        body.update(1 / 30, look: Self.still)
        let shared = body.bones[root]
        // Anywhere but the donut she keeps the clip's tail.
        body.update(CatOneBody.bedTailTime, look: Self.still)
        #expect(degrees(body.bones[root], shared) < 0.1)
        // In it, her tail comes up onto the ring over `bedTailTime`.
        body.inBed = "base-donutbed"
        body.update(CatOneBody.bedTailTime / 2, look: Self.still)
        let halfway = degrees(body.bones[root], shared)
        body.update(CatOneBody.bedTailTime, look: Self.still)
        let laid = degrees(body.bones[root], shared)
        #expect(halfway > 1 && halfway < laid)
        #expect(laid > 20)
        // In a cat bed, its own tail: out of the donut's and into the cat bed's.
        body.inBed = "catbed"
        body.update(1 / 30, look: Self.still)
        #expect(degrees(body.bones[root], shared) > 20)
        body.inBed = nil
        body.update(CatOneBody.bedTailTime * 1.1, look: Self.still)
        #expect(degrees(body.bones[root], shared) < 0.1)
        body.inBed = "base-donutbed"
        body.update(CatOneBody.bedTailTime * 1.1, look: Self.still)
        // On the way to her loaf it goes from its place sitting to its place lying, turning no faster from frame to
        // frame than the clip's own tail does (her body turns as she lies down, and her tail with it).
        func fastestTurn(inBed: Bool) throws -> Float {
            let walk = try CatOneBody(files)
            walk.inBed = inBed ? "base-donutbed" : nil
            walk.show(CatOneBody.home)
            walk.update(CatOneBody.bedTailTime, look: Self.still)
            walk.go(to: "loaf")
            var last = walk.bones[root]
            var largest: Float = 0
            while walk.isPlaying {
                walk.update(1 / 30, look: Self.still)
                largest = max(largest, degrees(walk.bones[root], last))
                last = walk.bones[root]
            }
            return largest
        }
        let laidTurn = try fastestTurn(inBed: true)
        let clipTurn = try fastestTurn(inBed: false)
        #expect(laidTurn < clipTurn + Self.bedTailExtraTurn, "\(laidTurn)° a frame against the clip's \(clipTurn)°")
    }

    @Test func lyingInTheDonutHerBodyIsLiftedOntoItsRim() throws {
        let files = try CatOneBody.Files(named: "MochiOne", drawn: false)
        let lifts = try #require(files.bedTails?.lifts?["base-donutbed"])
        // The last spine bone carries her head; the lift is laid on her tail and legs only.
        let head = try #require(files.body.rig.bones.firstIndex { $0.name == "spine.006" })
        // Her head's height in each pose, out of the donut and in it, once her tail and body have settled there.
        func headHeight(_ pose: String, inBed: Bool) throws -> Float {
            let body = try CatOneBody(files)
            body.inBed = inBed ? "base-donutbed" : nil
            body.show(pose)
            body.update(CatOneBody.bedTailTime * 1.1, look: Self.still)
            return body.bones[head].apply(.zero).y
        }
        for pose in ["loaf", "sleep"] {
            let lift = try #require(lifts[pose])
            // On the rim with her fore paws: her chest a few centimetres above the dish (mochi-base bed_tail.py).
            #expect(lift > 0.03)
            let raised = try headHeight(pose, inBed: true) - headHeight(pose, inBed: false)
            #expect(abs(raised - lift) < Self.liftTolerance, "\(pose): raised \(raised), lift \(lift)")
        }
    }

    /// Her head may rise this much more or less than the root's lift: her fore legs bend onto the rim as she lifts.
    private static let liftTolerance: Float = 0.005

    /// Degrees a frame her tail root may turn beyond the clip's own on a way between two places on the ring.
    private static let bedTailExtraTurn: Float = 4

    private static func loop(frames: Int = 4, speed: Float = 0.1) throws -> CatClip {
        let json = """
        {"fps": 10, "loop": true, "speed": \(speed), "bones": ["head"],
         "frames": [\((0..<frames).map { i in
            let q = simd_quatf(angle: Float(i) * 0.1, axis: [1, 0, 0])
            return "{\"rotations\": [[\(q.imag.x), \(q.imag.y), \(q.imag.z), \(q.real)]]}"
        }.joined(separator: ","))]}
        """
        var clip = try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
        clip.from = CatOneBody.walk
        clip.to = CatOneBody.walk
        return clip
    }

    @Test func aLoopComesRoundFromItsLastFrameToItsFirst() throws {
        let walk = try BoundClip(Self.loop(), bones: Self.bones)
        #expect(walk.period == 0.4)
        #expect(abs(Self.headAngle(walk.sampleLoop(0.35)) - 0.15) < 1e-4)
        #expect(abs(Self.headAngle(walk.sampleLoop(0.4))) < 1e-5)
        #expect(abs(Self.headAngle(walk.sampleLoop(0.45)) - 0.05) < 1e-4)
    }

    @Test func aLoopWithoutASpeedIsRefused() throws {
        let json = #"{"fps": 10, "loop": true, "from": "walk", "to": "walk", "bones": ["head"], "#
            + #""frames": [{"rotations": [[0,0,0,1]]}]}"#
        let decoded = try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
        #expect(throws: CatClip.Failure.self) { try BoundClip(decoded, bones: Self.bones) }
    }

    @Test func sheWalksByTheWaySheGoesNotByTheClockAndStopsWhenSheStops() throws {
        let clips = [try Self.raw("sit", "stand", a: 0, b: 0), try Self.raw("stand", "sit", a: 0, b: 0), try Self.loop()]
        let body = try Self.standingBody(clips)
        #expect(body.walks)
        #expect(body.canGo(to: CatOneBody.stand))
        #expect(body.library.route(from: CatOneBody.stand, to: CatOneBody.walk) == nil)
        body.update(0.1, look: Self.still, skinning: false, stride: 0)
        #expect(body.isWalking)
        for _ in 0..<10 { body.update(0.1, look: Self.still, skinning: false) }
        #expect(!body.isWalking)
    }

    /// A one-frame bend pose: the head turned left by `angle` as she turns left at `rate` rad/s.
    private static func bendPose(angle: Float = 0.2, rate: Float = 1) throws -> CatClip {
        let q = simd_quatf(angle: angle, axis: [0, 1, 0])
        let json = """
        {"fps": 30, "bend": \(rate), "bones": ["head"],
         "frames": [{"rotations": [[\(q.imag.x), \(q.imag.y), \(q.imag.z), \(q.real)]]}]}
        """
        var clip = try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
        clip.from = "walk_bend"
        clip.to = "walk_bend"
        return clip
    }

    /// A turn on the spot from standing: the hips turned about y by `degrees` over a second, about their own head.
    private static func turnClip(degrees: Float) throws -> CatClip {
        let json = """
        {"fps": 10, "from": "stand", "to": "stand", "turn": \(degrees), "bones": ["hips"],
         "frames": [\((0...10).map { i in
            let q = simd_quatf(angle: degrees * .pi / 180 * Float(i) / 10, axis: [0, 1, 0])
            return "{\"rotations\": [[\(q.imag.x), \(q.imag.y), \(q.imag.z), \(q.real)]]}"
        }.joined(separator: ","))]}
        """
        return try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
    }

    private static func walkingBody(_ more: [CatClip]) throws -> CatOneBody {
        try standingBody([try raw("sit", "stand", a: 0, b: 0), try raw("stand", "sit", a: 0, b: 0), try loop()] + more)
    }

    @Test func fastSheGallopsAndAtAWalkingPaceSheWalks() throws {
        var gallop = try Self.loop(speed: 0.4)
        gallop.from = CatOneBody.run
        gallop.to = CatOneBody.run
        let body = try Self.walkingBody([gallop])
        for _ in 0..<20 { body.update(0.05, look: Self.still, skinning: false, stride: 0.1 * 0.05) }
        #expect(body.runShare == 0)
        for _ in 0..<20 { body.update(0.05, look: Self.still, skinning: false, stride: 0.4 * 0.05) }
        #expect(body.runShare > 0.95)
        for _ in 0..<20 { body.update(0.05, look: Self.still, skinning: false) }
        #expect(body.runShare < 0.01 && !body.isWalking)
    }

    @Test func walkingSheBendsIntoHerTurnByItsRateAndStraightensOnceSheStops() throws {
        let body = try Self.walkingBody([try Self.bendPose(rate: 1)])
        body.update(0.1, look: Self.still, skinning: false, turn: 0.5)
        #expect(body.bend == 0)
        for _ in 0..<10 { body.update(0.1, look: Self.still, skinning: false, stride: 0.01, turn: 0.5) }
        #expect(abs(body.bend - 0.5) < 0.01)
        for _ in 0..<10 { body.update(0.1, look: Self.still, skinning: false, stride: 0.01, turn: -20) }
        #expect(abs(body.bend + 1) < 1e-3)
        for _ in 0..<20 { body.update(0.1, look: Self.still, skinning: false, turn: -2) }
        #expect(body.bend == 0)
    }

    /// A move from `base` to `ends`: the head nodding down and back over a second.
    private static func action(_ name: String, base: String, ends: String? = nil) throws -> CatClip {
        let json = """
        {"fps": 10, "action": "\(name)", "from": "\(base)", "to": "\(ends ?? base)", "bones": ["head"],
         "frames": [\((0...10).map { i in
            let q = simd_quatf(angle: 0.3 * sin(Float(i) / 10 * .pi), axis: [1, 0, 0])
            return "{\"rotations\": [[\(q.imag.x), \(q.imag.y), \(q.imag.z), \(q.real)]]}"
        }.joined(separator: ","))]}
        """
        return try JSONDecoder().decode(CatClip.self, from: Data(json.utf8))
    }

    @Test func aMoveStartsFromItsBasePoseAndIsNoWayBetweenPoses() throws {
        let body = try Self.walkingBody([try Self.action("highFive", base: "sit"),
                                         try Self.action("bow", base: "stand", ends: "stand")])
        #expect(body.base(of: "highFive") == CatOneBody.home)
        #expect(body.base(of: "bow") == CatOneBody.stand)
        #expect(body.base(of: "wave") == nil)
        #expect(body.library.clips.allSatisfy { $0.action == nil })
        body.perform("bow")
        #expect(body.shown == CatOneBody.stand && body.isPlaying)
        // Up to standing by its clip, then the bow.
        #expect(!body.isActing)
        body.update(1.05, look: Self.still, skinning: false)
        #expect(body.isPlaying && body.isActing)
        body.update(1.2, look: Self.still, skinning: false)
        #expect(!body.isPlaying && !body.isActing)
    }

    @Test func inHerLoafSheBreathesByItsLoopAndLeavesItAtOnceWhenAsked() throws {
        let body = try Self.standingBody([try Self.raw("sit", "loaf"), try Self.action("loaf", base: "loaf")])
        body.go(to: "loaf")
        body.update(1.2, look: Self.still, skinning: false)
        // The loop has begun: she rests, neither playing nor acting.
        body.update(0.1, look: Self.still, skinning: false)
        #expect(!body.isPlaying && !body.isActing)
        body.go(to: CatOneBody.home)
        #expect(body.shown == CatOneBody.home && body.isPlaying)
        body.update(1.5, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
    }

    @Test func fromTheSphinxSheSettlesIntoTheLowLoafAndRisesOutOfItBeforeLeaving() throws {
        let body = try Self.standingBody([
            try Self.raw("sit", "loaf"),
            try Self.action(CatOneBody.loafIn, base: "loaf", ends: "lowLoaf"),
            try Self.action("loaf", base: "lowLoaf"),
            try Self.action(CatOneBody.loafOut, base: "lowLoaf", ends: "loaf"),
        ])
        body.go(to: "loaf")
        body.update(1.2, look: Self.still, skinning: false)
        // Settling down and breathing are her rest, not a move under way.
        body.update(0.1, look: Self.still, skinning: false)
        #expect(!body.isPlaying && !body.isActing)
        body.update(3, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
        body.go(to: CatOneBody.home)
        #expect(body.shown == CatOneBody.home && body.isPlaying && body.isActing)
        // Up out of the low loaf (1 s), then the sphinx back to sitting (1 s).
        body.update(1.05, look: Self.still, skinning: false)
        #expect(body.isPlaying && !body.isActing)
        body.update(1.2, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
    }

    @Test func theShippedOneBodyHasNoPoseSplatPlacements() throws {
        let files = try CatOneBody.Files(named: "MochiOne", drawn: false)
        #expect(files.holds.isEmpty)
    }

    @Test func sheKnowsHowLongHerClipsStillTakeToBringHerIntoHerPose() throws {
        let body = try Self.standingBody([try Self.raw("sit", "loaf")])
        #expect(body.remaining == 0)
        body.go(to: "loaf")
        #expect(abs(body.remaining - 1) < 1e-4)
        body.update(0.7, look: Self.still, skinning: false)
        #expect(abs(body.remaining - 0.3) < 1e-4)
        body.update(0.5, look: Self.still, skinning: false)
        #expect(body.remaining == 0)
    }

    @Test func withHerLoafHeldByItsSplatSheNeitherSettlesLowerNorRisesBeforeLeaving() throws {
        let body = try Self.standingBody([
            try Self.raw("sit", "loaf"),
            try Self.action(CatOneBody.loafIn, base: "loaf", ends: "lowLoaf"),
            try Self.action("loaf", base: "lowLoaf"),
            try Self.action(CatOneBody.loafOut, base: "lowLoaf", ends: "loaf"),
        ])
        body.breathesInLoaf = false
        body.go(to: "loaf")
        body.update(1.2, look: Self.still, skinning: false)
        body.update(3, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
        body.go(to: CatOneBody.home)
        #expect(body.isPlaying && !body.isActing)
        body.update(1.2, look: Self.still, skinning: false)
        #expect(!body.isPlaying)
    }

    @Test func aLargeTurnOnTheSpotPlaysItsClipAndCarriesHerRoundByTheAngle() throws {
        let body = try Self.walkingBody([try Self.turnClip(degrees: 90), try Self.turnClip(degrees: -90)])
        #expect(!body.canTurn(by: 1))
        body.show(CatOneBody.stand)
        #expect(!body.canTurn(by: 0.3))
        #expect(body.canTurn(by: -1))
        let angle: Float = 1.2
        #expect(body.startTurn(by: angle) == 1)
        var carry = try #require(body.advanceTurn(0.5))
        #expect(!carry.done && body.isTurning)
        #expect(abs(carry.yaw - angle / 2) < 1e-3)
        carry = try #require(body.advanceTurn(1))
        #expect(carry.done && !body.isTurning)
        #expect(abs(carry.yaw - angle) < 1e-4)
        // She comes round about the hips' head, which stays where it was.
        let hips = try CatRig.Files(named: "MochiStanding", drawn: false, in: .main).rig.bones
            .first { $0.name == "hips" }?.head ?? .zero
        let pivot = SIMD3(hips.x, 0, hips.z)
        #expect(simd_distance(carry.motion.apply(pivot), pivot) < 1e-4)
        #expect(body.advanceTurn(0.1) == nil)
    }
}
