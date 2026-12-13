import Foundation
import Design
import MischiefInterface
import Observation
import SchoolInterface
import Pet
import simd

/// What the couple did for the cat, and who they are: the brain's input. Once paired it is the pair's journal from
/// its room (``CatLife``), so both phones raise the same cat.
protocol CatEventSource: AnyObject {
    var events: [LifeEvent] { get }
    var context: LifeContext { get }
    /// The cat's seed: the room's, the same on both phones, so both see the same cat.
    var seed: UInt64 { get }
    /// This phone's account in `context.partners`.
    var me: String { get }
    /// Calls `handler` with each change, so a brain takes it at once, until it returns false.
    func observe(_ handler: @escaping (CatLifeChange) -> Bool)
    func record(_ kind: LifeEvent.Kind)
}

enum CatLifeChange {
    /// One new event, this phone's or the partner's.
    case event(LifeEvent)
    /// A different cat: the room's seed or birth arrived, or the pair changed. The brain restarts from `events`.
    case reset
}

protocol CatAnalytics: AnyObject {
    func catChanged(from: CatMind?, to: CatMind, cause: String)
    /// Something one of the couple did that the cat answered.
    func coupleEvent(_ name: String)
}

final class NoCatAnalytics: CatAnalytics {
    func catChanged(from: CatMind?, to: CatMind, cause: String) {}
    func coupleEvent(_ name: String) {}
}

/// Mochi's brain in a room: steps a ``CatBrainRunner`` on the wall clock, reads it as the owner's
/// ``CatMind`` and plays it through ``NookiCatScript`` with the original walker and habits. It publishes
/// what the Labs card shows only when it changes.
@Observable
final class CatDirector {
    private(set) var mind: CatMind?
    private(set) var path = ""
    private(set) var needs: PetNeeds?
    private(set) var lastEvent = "–"
    /// What put her back in view, for the observatory; she should never need it.
    private(set) var resets: [String] = []
    private(set) var top: [CatUtilityScore] = []
    private(set) var rest = NookiRestPose.sit
    private(set) var spot = NookiSpot.home
    /// Set while the Labs tour plays, instead of the brain.
    private(set) var touring = false
    /// Nil for the real clock.
    private(set) var forcedHour: Double?
    /// The Labs observatory's speed: how many brain seconds pass in each real one.
    private(set) var speed = 1.0
    /// The last stretches of her life, newest last; set only when one begins.
    private(set) var timeline: [CatObservation] = []
    /// Whether the Labs card is on screen; the scores it shows are worked out only then.
    @ObservationIgnored var observing = false

    /// What her sheet tells beyond her needs: her day, her nature and her favourite spot. Worked out when asked; nil
    /// until the brain drives her.
    var about: CatAbout? {
        guard needs != nil else { return nil }
        return runner.brain.about(events: source.events)
    }

    /// A launch argument (`-labs.catBrainTour YES`) that starts the tour at once, for recordings.
    static let tourKey = "labs.catBrainTour"

    /// Seconds between the brain's looks, in real time: the cat's moves last seconds, so four a second is plenty.
    static let thinkEvery = 0.25

    /// Hours away after which opening the app is a homecoming she greets.
    static let greetAfter: TimeInterval = 3 * 3600
    private static let lastSeenKey = "cat.brain.lastSeen"

    /// When a room last ran her, kept about once a minute; nil on a phone that never has.
    static func lastSeen(in defaults: UserDefaults) -> Date? {
        defaults.object(forKey: lastSeenKey) as? Date
    }

    @ObservationIgnored private let walker: CatWalker
    @ObservationIgnored private var spots: [NookiSpot: CatWalker.Destination]
    @ObservationIgnored private let source: CatEventSource
    @ObservationIgnored private let analytics: CatAnalytics
    @ObservationIgnored private let defaults: UserDefaults
    /// Which way the camera is from the room's middle, along the floor, for where "at you" is.
    @ObservationIgnored private let cameraDirection: () -> SIMD3<Float>
    @ObservationIgnored private var runner: CatBrainRunner
    @ObservationIgnored private var script: NookiCatScript
    @ObservationIgnored private var look = NookiLook.around
    @ObservationIgnored private var liveUntil = 0.0
    @ObservationIgnored private var holdUntil = 0.0
    /// Labs: the rest pose she keeps whatever the brain asks, staying where she is; nil lets the brain choose.
    private(set) var heldRest: NookiRestPose?
    /// Until then her head turns toward the room's back, where the partner would come in.
    @ObservationIgnored private var glanceUntil = 0.0
    @ObservationIgnored private var cues = CatCues()
    /// When strokes on this phone came, the last few seconds of them, to tell a long stroke.
    @ObservationIgnored private var strokes: [Double] = []
    @ObservationIgnored private var partnerLastArrived = -Double.infinity
    @ObservationIgnored private var restAfterKnead: (pose: NookiRestPose, at: Double)?
    @ObservationIgnored private var lastKnead = -Double.infinity
    @ObservationIgnored private var ateThisMeal = false
    @ObservationIgnored private var fedAt = -Double.infinity
    @ObservationIgnored private var lastSniffTrip = -Double.infinity
    /// Whether she loafs rather than sits at the spot she stopped at last.
    @ObservationIgnored private var loafChoice: (spot: NookiSpot, loafs: Bool)?
    /// While the partner's mouse is hunted, where her head points to give it away.
    @ObservationIgnored private var tellTale: (spot: NookiSpot, until: Double)?
    @ObservationIgnored private var nextThink = 0.0
    @ObservationIgnored private var clock = CatClock(now: Date.now.timeIntervalSince1970)
    @ObservationIgnored private var observatory = CatObservatory()
    @ObservationIgnored private var nextSeen = 0.0
    @ObservationIgnored var paused = false
    @ObservationIgnored private var tour: (start: Double, petted: Set<Double>)?
    /// Whether the brain drives her; read a few times a second, so the Labs switch takes effect at once.
    @ObservationIgnored private let enabled: () -> Bool
    /// Whether she has an attention of her own; read as often as `enabled`.
    @ObservationIgnored private let lively: () -> Bool

    init(walker: CatWalker, spots: [NookiSpot: CatWalker.Destination], source: CatEventSource,
         analytics: CatAnalytics, defaults: UserDefaults = .standard,
         enabled: @escaping () -> Bool = { AppSettings.catBrain },
         lively: @escaping () -> Bool = { AppSettings.livelyCat }, cameraDirection: @escaping () -> SIMD3<Float>) {
        self.lively = lively
        self.walker = walker
        self.spots = spots
        self.source = source
        self.analytics = analytics
        self.defaults = defaults
        self.cameraDirection = cameraDirection
        self.enabled = enabled
        let available = Set(spots.keys).union([.home])
        script = NookiCatScript(spots: available)
        runner = CatBrainRunner(events: source.events, now: Date.now.timeIntervalSince1970, context: source.context,
                                seed: source.seed, room: NookiSpot.affordances(available))
        if defaults.bool(forKey: Self.tourKey) { startTour() }
        source.observe { [weak self] change in
            guard let self else { return false }
            switch change {
            case .event(let event): receive(event)
            case .reset: restart(events: source.events, lastEvent: "the pair's cat")
            }
            return true
        }
    }

    /// The room's places changed, as the player stood a piece in it or took one away: the script and the brain's
    /// room follow, and she keeps what she is doing.
    func update(spots new: [NookiSpot: CatWalker.Destination]) {
        guard Set(new.keys) != Set(spots.keys) else {
            spots = new
            return
        }
        spots = new
        let available = Set(new.keys).union([.home])
        script = NookiCatScript(spots: available)
        runner.setRoom(NookiSpot.affordances(available), weather: runner.brain.weather)
    }

    // MARK: - The couple

    /// A stroke on this phone: she leans in now and the brain hears of it.
    func petted() {
        let now = Date.now.timeIntervalSince1970
        strokes = strokes.filter { now - $0 < Self.longStroke.seconds } + [now]
        if strokes.count >= Self.longStroke.count { askLongStroke(at: now) }
        if walker.canPlay(.headbutt) { cues.ask(.headbutt, at: now) }
        live(.petted(.head), for: 2.5)
        source.record(.pet)
        analytics.coupleEvent("pet")
    }

    /// The app came to the front; after a few hours away she comes to greet you.
    func appOpened(now: Date = .now) {
        let last = Self.lastSeen(in: defaults)
        defaults.set(now, forKey: Self.lastSeenKey)
        guard let last, now.timeIntervalSince(last) >= Self.greetAfter else { return }
        live(.greeting, for: 4)
        cues.ask(.wave, at: now.timeIntervalSince1970, after: 2)
        lastEvent = "greeting after \(Int(now.timeIntervalSince(last) / 3600)) h"
        analytics.coupleEvent("greeting")
    }

    /// The partner opened the app on their phone: her ears go up and she looks toward the door for a moment.
    func partnerArrived() {
        let now = Date.now.timeIntervalSince1970
        if now - partnerLastArrived >= Self.partnerBackAfter { cues.ask(.wave, at: now, after: 1.5) }
        partnerLastArrived = now
        if walker.lively {
            walker.behavior.notice(.partner, .heard, bearing: Bool.random() ? -2 : 2, salience: 1, hold: 2.5)
        } else {
            walker.perform(.listen)
        }
        glanceUntil = Date.now.timeIntervalSince1970 + 3
        lastEvent = "partner here"
        analytics.coupleEvent("partnerHere")
    }

    /// She stays at `spot` a minute before the brain moves her on; a toy is a game.
    func sent(to spot: NookiSpot) {
        holdUntil = Date.now.timeIntervalSince1970 + 60
        lastEvent = "sent to \(spot.rawValue)"
        if spot == .ball || spot == .basket { source.record(.play) }
    }

    // MARK: - The toy mouse

    /// The seeker looked somewhere for the mouse she knows the place of. Cold looks get a yawn and a turned head, warm ones
    /// ears and a glance, hot ones a sniff, and after a few misses she walks to it and sits by it.
    func mischief(_ hint: MischiefHint) {
        let now = Date.now.timeIntervalSince1970
        switch hint {
        case .away:
            walker.perform(.yawn)
            glanceUntil = now + 3
            lastEvent = "mouse: cold"
        case .curious:
            walker.perform(.flick)
            lastEvent = "mouse: cool"
        case .turns(let spot):
            walker.perform(.listen)
            tell(spot, until: now + 5)
            lastEvent = "mouse: warm"
        case .sniffs(let spot):
            walker.perform(.twitch)
            tell(spot, until: now + 5)
            visit(spot, for: 20)
            lastEvent = "mouse: hot"
        case .leads(let spot):
            tell(spot, until: now + 30)
            visit(spot, for: 40)
            lastEvent = "mouse: led to it"
        case .pounces(let spot):
            visit(spot, for: 20)
            walker.hop()
            lastEvent = "mouse: found"
        }
    }

    /// A trick asked for at the school, or what she does instead. Her own plans wait while she does it.
    func school(_ move: SchoolMove) {
        holdUntil = max(holdUntil, Date.now.timeIntervalSince1970 + 4)
        switch move {
        case .trick(.spin): walker.spin()
        case .trick(.jump): walker.hop()
        case .trick(.highFive): walker.pats()
        case .trick(.bow): walker.crouch()
        case .flub(.yawn): walker.perform(.yawn)
        case .flub(.groom): walker.perform(.groom)
        case .flub(.tilt): walker.perform(.tilt)
        case .flub(.shake): walker.perform(.shake)
        }
        lastEvent = "school: \(move)"
    }

    private func tell(_ spot: MischiefSpot, until: Double) {
        guard let spot = NookiSpot(rawValue: spot.rawValue) else { return }
        tellTale = (spot, until)
    }

    private func visit(_ spot: MischiefSpot, for seconds: Double) {
        guard let spot = NookiSpot(rawValue: spot.rawValue) else { return }
        guard spot == .home || spots[spot] != nil else { return }
        holdUntil = Date.now.timeIntervalSince1970 + seconds
        walker.go(to: spot == .home ? nil : spots[spot])
    }

    private func receive(_ event: LifeEvent) {
        let now = Date.now.timeIntervalSince1970
        runner.receive([event], now: now)
        lastEvent = "\(event.kind.rawValue) by \(event.by)"
        nextThink = 0
    }

    private func live(_ interaction: CatInteraction, for seconds: Double) {
        runner.live = interaction
        liveUntil = Date.now.timeIntervalSince1970 + seconds
        nextThink = 0
    }

    // MARK: - Labs

    /// Runs the brain `speed` times faster than the wall clock, from now.
    func set(speed: Double) {
        clock.set(speed: speed, at: Date.now.timeIntervalSince1970)
        self.speed = speed
        lastEvent = "speed x\(Int(speed))"
        nextThink = 0
    }

    /// Plays a script of `group` now, instead of what utility chose.
    func force(group: CatActivityGroup) {
        runner.force(group)
        lastEvent = "forced \(group.rawValue)"
        nextThink = 0
    }

    /// Keeps her resting in `pose` where she is, or hands her rest back to the brain with nil.
    func hold(rest pose: NookiRestPose?) {
        heldRest = pose
        lastEvent = pose.map { "held \($0.rawValue)" } ?? "rest let go"
        if let pose { walker.settle(pose) }
    }

    /// One step of a pose script: rest in a pose, or walk off to a spot or home, sitting there.
    private enum ScriptStep {
        case rest(NookiRestPose)
        case away
        case home
    }

    /// Holds each step of `script` for its seconds once she has stopped moving, then lets go: "sit:4 loaf:6 away:8",
    /// where `away` walks her to the room's first spot (or on a short trip without one) and `home` back. For recording
    /// her changes of pose without the brain card over the room (`-catPoseScript`).
    func play(poseScript script: String) {
        let steps = script.split(separator: " ").compactMap { step -> (ScriptStep, Double)? in
            let parts = step.split(separator: ":")
            guard parts.count == 2, let seconds = Double(parts[1]) else { return nil }
            switch String(parts[0]) {
            case "away": return (.away, seconds)
            case "home": return (.home, seconds)
            case let name: return NookiRestPose(rawValue: name).map { (.rest($0), seconds) }
            }
        }
        // Held from the start, so the brain sends her nowhere while the script waits for her to stop.
        hold(rest: .sit)
        Task { [weak self] in
            for (step, seconds) in steps {
                // A walk takes as long as it takes; each step starts once she has arrived and stopped.
                while self?.walker.moving == true { try? await Task.sleep(for: .seconds(0.25)) }
                self?.play(step)
                try? await Task.sleep(for: .seconds(seconds))
            }
            self?.hold(rest: nil)
        }
    }

    private func play(_ step: ScriptStep) {
        switch step {
        case .rest(let pose):
            hold(rest: pose)
        case .away:
            hold(rest: .sit)
            let first = spots.keys.sorted { $0.rawValue < $1.rawValue }.first
            if let first, let spot = spots[first] { walker.go(to: spot) } else { walker.trip() }
        case .home:
            hold(rest: .sit)
            walker.go(to: nil)
        }
    }

    /// Sends the couple's `kind` of event as if one of them had.
    func send(_ kind: LifeEvent.Kind) {
        source.record(kind)
        analytics.coupleEvent(kind.rawValue)
    }

    /// What she has been doing, as text to paste.
    func noteReset(_ reason: String) {
        print("cat reset: \(reason)")
        resets.append(reason)
        if resets.count > 5 { resets.removeFirst() }
    }

    func log() -> String {
        let now = clock.sim(at: Date.now.timeIntervalSince1970)
        return observatory.log(
            now: now, speed: speed, utcOffset: source.context.utcOffset, seed: source.seed,
            top: runner.brain.scores)
    }

    /// Plays ``CatMindTour/standard`` through the script and walker, then hands her back to the brain.
    func startTour() {
        tour = (clock.sim(at: Date.now.timeIntervalSince1970), [])
        touring = true
        lastEvent = "tour"
        nextThink = 0
    }

    /// Sets the brain's clock to `hour` today, or back to the real time with nil, starting the brain again from
    /// this phone's events.
    func force(hour: Double?) {
        forcedHour = hour
        restart(events: source.events, lastEvent: hour.map { String(format: "clock at %02.0f:00", $0) } ?? "real clock")
    }

    /// Starts the brain again as a cat left alone for `hours`: hungry, lonely, bored and tired.
    func neglect(hours: Double = 16) {
        var context = source.context
        context.born = Date(timeIntervalSince1970: clock.sim(at: Date.now.timeIntervalSince1970) - hours * 3600)
        restart(events: [], context: context, lastEvent: "alone \(Int(hours)) h")
    }

    /// A pet from Labs: she leans into it as into a stroke on the room.
    func pet() {
        walker.pet()
        petted()
    }

    func feed() {
        fedAt = Date.now.timeIntervalSince1970
        cues.ask(.happy, at: fedAt, after: 0.5)
        source.record(.feed)
        analytics.coupleEvent("feed")
    }

    func greet() {
        live(.greeting, for: 4)
        cues.ask(.wave, at: Date.now.timeIntervalSince1970, after: 2)
        lastEvent = "greeting"
    }

    /// A sudden tap beside her: standing, she startles; sitting, her ears go to it. At most once in a few minutes.
    func startled() {
        let now = Date.now.timeIntervalSince1970
        guard cues.allows(.startle, at: now), heldRest == nil else { return }
        if walker.canPlay(.startle) {
            cues.ask(.startle, at: now)
        } else {
            cues.mark(.startle, at: now)
            walker.perform(.listen)
        }
    }

    /// Before she lies down in her bed she kneads it now and then, the rest waiting until she is done.
    private func kneads(before pose: NookiRestPose, at now: Double) -> Bool {
        let real = Date.now.timeIntervalSince1970
        guard restAfterKnead == nil, pose != .sit, here == .home, walker.rest == .sit, walker.canPlay(.knead),
              real - lastKnead >= Self.kneadGap, Double.random(in: 0..<1) < Self.kneadChance,
              let length = walker.length(of: .knead)
        else { return false }
        lastKnead = real
        walker.play(.knead)
        restAfterKnead = (pose, real + Double(length))
        return true
    }

    /// Asked to sit somewhere that is not her bed, she sometimes loafs instead, deciding once each place she stops.
    private func loafs(for pose: NookiRestPose) -> NookiRestPose {
        guard pose == .sit, here != .home, walker.canLoaf else { return pose }
        let spot = here
        if loafChoice?.spot != spot {
            loafChoice = (spot, Double.random(in: 0..<1) < Self.loafChance)
        }
        return loafChoice?.loafs == true ? .loaf : pose
    }

    /// The share of stops away from her bed where she loafs rather than sits.
    private static let loafChance = 0.3

    /// The rest the brain asked for once her kneading is over.
    private func restAfterKneading(at real: Double) {
        guard let pending = restAfterKnead, real >= pending.at else { return }
        restAfterKnead = nil
        walker.settle(heldRest ?? pending.pose)
    }

    /// Eats at the bowl by her one body's clip, once a meal.
    private func eatAtBowl() {
        guard mind == .eating else {
            ateThisMeal = false
            return
        }
        guard !ateThisMeal, here == .bowl, !walker.moving else { return }
        let fresh = Date.now.timeIntervalSince1970 - fedAt < Self.freshFood
        ateThisMeal = walker.eat(rounds: Self.eatRounds, sniffing: fresh)
    }

    /// A piece just stood in the room: she goes to it and sniffs it, at most every couple of minutes, and the brain
    /// leaves her there a little.
    func sniffNew(_ way: CatWalker.Destination) {
        let now = Date.now.timeIntervalSince1970
        guard heldRest == nil, now - lastSniffTrip >= Self.sniffGap else { return }
        lastSniffTrip = now
        holdUntil = now + Self.sniffStay
        walker.go(to: way)
        lastEvent = "sniff a new piece"
    }

    /// Seconds after food is put down that it is new to her, worth a sniff before she eats.
    private static let freshFood: Double = 600
    private static let sniffGap: Double = 120
    private static let sniffStay: Double = 20
    private static let kneadGap: Double = 300
    private static let kneadChance = 0.5
    /// Loops of her eating clip a meal takes.
    private static let eatRounds = 3

    /// After a long stroke she wriggles happily, and now and then rolls onto her back for more instead, or hugs the
    /// hand there and kicks.
    private func askLongStroke(at now: Double) {
        let roll = Double.random(in: 0..<1) < Self.rollOverChance
        let hug = roll && Bool.random() ? CatCues.Cue.grab : .rollOver
        cues.ask(roll && cues.allows(hug, at: now) ? hug : .happy, at: now, after: 0.8)
    }

    /// The share of long strokes she rolls over for, when a roll is not too recent.
    private static let rollOverChance = 0.3
    /// Strokes within so many seconds that make a long stroke.
    private static let longStroke = (count: 4, seconds: 8.0)
    /// Seconds the partner is away before coming back gets a wave.
    private static let partnerBackAfter: Double = 1800
    /// Radians off facing the camera within which she waves hello.
    private static let waveFacing: Float = 1.0

    /// Plays a room cue that is due and she can do now; a wave only while she faces whoever watches.
    private func playCue(at now: Double) {
        let cue = cues.next(at: now) { cue in
            guard walker.canPlay(cue.action) else { return false }
            return cue != .wave || facesCamera()
        }
        guard let cue else { return }
        walker.play(cue.action)
        lastEvent = "cue \(cue)"
    }

    private func facesCamera() -> Bool {
        let d = cameraDirection()
        let toward = atan2(-d.x, -d.z)
        return abs(atan2(sin(toward - walker.heading), cos(toward - walker.heading))) < Self.waveFacing
    }

    private func restart(events: [LifeEvent], context: LifeContext? = nil, lastEvent: String) {
        let now = clock.sim(at: Date.now.timeIntervalSince1970)
        var context = context ?? source.context
        if let forcedHour {
            let local = now.truncatingRemainder(dividingBy: 86400)
            context.utcOffset = Int(forcedHour * 3600 - local)
        }
        runner = CatBrainRunner(events: events, now: now, context: context, seed: source.seed, room: runner.brain.room)
        observatory = CatObservatory()
        timeline = []
        self.lastEvent = lastEvent
        nextThink = 0
    }

    // MARK: - Each frame

    func update(_ dt: Float) {
        guard !paused else { return }
        let real = Date.now.timeIntervalSince1970
        if real >= nextSeen {
            defaults.set(Date(timeIntervalSince1970: real), forKey: Self.lastSeenKey)
            nextSeen = real + 60
        }
        if runner.live != nil, real >= liveUntil { runner.live = nil }
        playCue(at: real)
        restAfterKneading(at: real)
        guard real >= nextThink else { return }
        nextThink = real + Self.thinkEvery
        liven(at: real)
        guard drive(enabled()) else { return }
        think(clock.sim(at: real))
        if walker.directed { walker.behavior.focus = focus() }
    }

    /// Gives her an attention of her own or takes it away, as the Labs switch stands, and keeps it told of what
    /// stands in the room and of how curious a cat she is. The seed takes the clock in, so no two visits play alike.
    /// The Labs switch for her bodies dissolving into each other is read here too.
    private func liven(at real: Double) {
        walker.dissolve = AppSettings.softSwap ? 0.2 : 0
        walker.liven(seed: lively() ? source.seed ^ UInt64(max(real, 0)) : nil)
        guard walker.lively else { return }
        walker.interests = spots.compactMap { spot, destination in
            destination.path.last.map { (spot.rawValue, $0.at, Self.interest(in: spot)) }
        }
        walker.behavior.curious = Float(runner.brain.personality.curious)
    }

    /// How much she cares to look at each place from across the room.
    private static func interest(in spot: NookiSpot) -> Float {
        switch spot {
        case .sill, .windowSeat: 0.5
        case .bowl: 0.35
        case .ball, .basket, .tree, .post: 0.3
        case .home, .front, .sofa, .catBed, .crate: 0.2
        }
    }

    /// Hands her to the brain or back to its original timers, sitting and wide awake. Returns whether the brain drives.
    private func drive(_ on: Bool) -> Bool {
        guard on != walker.directed else { return on }
        if !on {
            walker.settle(.sit)
            guard walker.rest == .sit else { return true }
            walker.behavior.focus = nil
            walker.behavior.sleepiness = 0
        } else {
            script = NookiCatScript(spots: script.spots)
        }
        walker.directed = on
        return on
    }

    private func think(_ now: Double) {
        runner.advance(to: now)
        var frame = runner.frame
        var mind = CatMind(frame.stack, hour: runner.brain.hour(at: now))
        if let tour {
            if let (stop, start) = CatMindTour.standard.stop(at: now - tour.start) {
                frame = CatMindTour.frame(stop, start: tour.start + start)
                mind = CatMind(stop.stack, hour: 12)
                if stop.pet, !tour.petted.contains(start) {
                    self.tour?.petted.insert(start)
                    walker.pet()
                    lastEvent = "pet (tour)"
                }
            } else {
                self.tour = nil
                touring = false
                lastEvent = "tour over"
            }
        }
        observatory.observe(
            frame.stack, at: now,
            cause: runner.brain.transitions.last?.cause.rawValue ?? (frame.stack.interaction == nil ? "start" : "touch"))
        if observatory.episodes.last?.start != timeline.last?.start || observatory.episodes.count != timeline.count {
            timeline = observatory.episodes
        }
        if mind != self.mind {
            if self.mind == .eating { cues.ask(.lickLips, at: Date.now.timeIntervalSince1970, after: 0.8) }
            let cause = runner.brain.transitions.last?.cause.rawValue ?? (frame.stack.interaction == nil ? "start" : "touch")
            analytics.catChanged(from: self.mind, to: mind, cause: cause)
            self.mind = mind
        }
        eatAtBowl()
        if walker.moving { loafChoice = nil }
        let body = NookiCatBody(moving: walker.moving, at: here, rest: walker.rest)
        for intent in script.next(frame, mind: mind, body: body, now: now) { apply(intent, now: now) }
        publish(frame, now: now)
    }

    private var here: NookiSpot {
        guard let id = walker.place else { return .home }
        return spots.first { $0.value.id == id }?.key ?? .home
    }

    private func apply(_ intent: NookiCatIntent, now: Double) {
        switch intent {
        case .go(let spot, let stretch):
            guard now >= holdUntil, heldRest == nil else { return }
            walker.go(to: spot == .home ? nil : spots[spot], stretch: stretch)
        case .rest(let pose):
            let pose = heldRest ?? loafs(for: pose)
            if kneads(before: pose, at: now) { return }
            walker.settle(pose)
        case .act(let act):
            switch act {
            case .yawn: walker.perform(.yawn)
            case .slowBlink: walker.perform(.slowBlink)
            case .listen: walker.perform(.listen)
            case .twitch: walker.perform(.twitch)
            case .flick: walker.perform(.flick)
            case .curl: walker.perform(.curl)
            case .groom: walker.perform(.groom)
            case .pats: if heldRest == nil { walker.pats() }
            case .shake: walker.perform(.shake)
            case .tilt: walker.perform(.tilt)
            case .chatter: walker.perform(.chatter)
            case .track: walker.perform(.track)
            case .lookUp: walker.perform(.lookUp)
            case .crouch: if heldRest == nil { walker.crouch() }
            case .pounce: if heldRest == nil { walker.hop() }
            case .spin: if heldRest == nil { walker.spin() }
            }
        case .look(let look):
            self.look = look
        case .drowse(let amount):
            walker.behavior.sleepiness = Float(amount)
        }
    }

    /// Her head's heading for `look`, relative to her body and within what her neck turns.
    private func focus() -> Float? {
        let target: SIMD3<Float>
        let now = Date.now.timeIntervalSince1970
        let look = now < glanceUntil ? NookiLook.away : tellTale.flatMap { now < $0.until ? NookiLook.spot($0.spot) : nil } ?? look
        switch look {
        case .around: return nil
        case .camera, .away:
            target = walker.at + cameraDirection() * (look == .away ? -1 : 1)
        case .window:
            guard let sill = spots[.sill]?.path.last?.at else { return nil }
            target = sill
        case .spot(let spot):
            guard let at = spots[spot]?.path.last?.at else { return nil }
            target = at
        }
        let d = target - walker.at
        let heading = atan2(-d.x, -d.z)
        let turn = atan2(sin(heading - walker.heading), cos(heading - walker.heading))
        return min(max(turn, -0.6), 0.6)
    }

    private func publish(_ frame: CatBrainFrame, now: Double) {
        let path = frame.stack.path
        if path != self.path { self.path = path }
        let needs = runner.brain.needs
        if needs != self.needs { self.needs = needs }
        if observing {
            let top = Array(runner.brain.scores.sorted { $0.score > $1.score }.prefix(3))
            if top != self.top { self.top = top }
        }
        if walker.rest != rest { rest = walker.rest }
        if here != spot { spot = here }
    }
}
