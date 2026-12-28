import BilletKit
import DecorInterface
import FeatureGames
import GamesInterface
import KitchenInterface
import MomentsInterface
import Observation
import MischiefInterface
import Pet
import RealityKit
import RoomInterface
import ServerSync
import SwiftUI
import WidgetInterface
import WidgetKit
import WindowViews
import Wire

/// The room's one handle for the rest of the app: it owns the scenes, the corner a game is played in and the
/// cat's coarse status, takes commands (`RoomControlling`) and reports taps as `RoomEvent`s. The shell holds it
/// and never reads a scene.
@MainActor
@Observable
final class RoomController: RoomControlling, CatStatusProviding {
    let events: AsyncStream<RoomEvent>
    @ObservationIgnored let emit: AsyncStream<RoomEvent>.Continuation

    private(set) var status = CatStatus()
    /// The label of the animation Play all is showing, while it plays.
    private(set) var showcase: String?
    private(set) var game: MiniGame?
    /// Where the game is played, while one is.
    private(set) var scenery: GameScenery = .room
    /// The corner the game is played in, while its scenery is one.
    private(set) var corner: TabletopRoom?
    /// What the kitchen corner is open for, while a cook or a taste is played.
    @ObservationIgnored private(set) var kitchenOrder: KitchenOrder?
    /// The kitchen corner's ear for the table's answers, while a cook is played.
    @ObservationIgnored private var kitchenListener: ((KitchenReply) -> Void)?
    /// Bumped for every pet, so the heart bubble pulses.
    private(set) var petPulse = 0

    private(set) var home: DioramaScene?
    private(set) var city: CityRoomScene?
    private(set) var board: BoardRoomScene?
    private(set) var shown: RoomScene = .home
    /// The cat's life the brain runs on; `connectCat` makes it the pair's.
    @ObservationIgnored let catLife: CatLife
    @ObservationIgnored let probe = RoomProbe()
    @ObservationIgnored let pixels = RoomPixels()
    /// What stands over the room while it is not drawn (`RoomController+Cover`).
    @ObservationIgnored let cover: Store<RoomCoverMachine>
    /// The picture the cover shows, while it stands.
    var picture: RoomPicture?
    /// A picture kept from an earlier launch covers this one: the shell needs no splash.
    @ObservationIgnored let coversLaunch: Bool
    @ObservationIgnored let keptPicture: RoomKeptPicture
    /// The room the cover waits on, and whether its view has its full size again after a point.
    @ObservationIgnored var coverTarget: RoomScene = .home
    @ObservationIgnored var roomSized = false
    /// The room and its frame count when the wait began to count frames drawn at full size.
    @ObservationIgnored var settleFrom: (room: ObjectIdentifier, frame: Int, drawn: Int)?
    /// When the Living room's picture was last kept, so a busy session doesn't write it again and again.
    @ObservationIgnored var keptAt: TimeInterval?
    @ObservationIgnored private var publishedNeeds: CatNeedsGlance?
    /// The spots last told to the shell, so it hears only a change.
    @ObservationIgnored var spotsTold = MischiefSpotMap()
    /// The Bedroom's spots and the layout they were found in.
    @ObservationIgnored var bedroomPointsKnown: (layout: DecorLayout, points: [MischiefSpot: MischiefSpotMap.Point])?
    /// The toy mouse the shell last asked to see, and the one entity that draws it.
    @ObservationIgnored var mouseShown: MischiefMouse?
    @ObservationIgnored private(set) lazy var toyMouse = ToyMouse()

    @ObservationIgnored private let usesStandIn: Bool
    @ObservationIgnored private let ownLoop: Bool
    /// The renderer and frame loop the room draws with, kept for the app's life: the room's
    /// entities live in it, and a renderer freed and made again would draw them blank.
    @ObservationIgnored private(set) lazy var loop: RoomRenderLoop? = ownLoop ? RoomRenderLoop() : nil
    @ObservationIgnored private lazy var standIn = CatRoom()
    /// An empty room the room's view holds while no room can be seen (see `RoomStage`).
    @ObservationIgnored private(set) lazy var offStage = CatRoom()
    @ObservationIgnored private var polaroids: [UIImage] = []
    @ObservationIgnored private var polaroidSlots = MomentWall.freeSlots
    @ObservationIgnored private var motes = false
    /// Lazy: its first materials start RealityKit, seconds on a slow phone, so it is made by `load()` after the launch
    /// and not with the controller, which Home makes before its first frame.
    @ObservationIgnored private(set) lazy var decorStage = DecorStage()
    @ObservationIgnored let perf = RoomPerfCoordinator()
    /// What Labs switches off, and what the quality tier does; the scene holds back both.
    @ObservationIgnored var labsSwitches = RoomPerfSwitches()
    @ObservationIgnored private var governed = RoomRendering()
    @ObservationIgnored private var lampChoice: Bool?
    @ObservationIgnored private var lampsFade = true
    /// Where the player's finger is and was, and when a game began, for the quality governor's idea of a quiet room.
    @ObservationIgnored private var fingerDown = false
    @ObservationIgnored private var lastTouch = ProcessInfo.processInfo.systemUptime
    @ObservationIgnored private var lastMoved = ProcessInfo.processInfo.systemUptime
    @ObservationIgnored private var gameStarted: TimeInterval?
    @ObservationIgnored var decor = RoomDecor()
    @ObservationIgnored var play = RoomPlay.none
    @ObservationIgnored let playGlow = PlayGlow()
    @ObservationIgnored var decorRetries = 0
    /// Whether the room has been dressed once: pieces there from the start are nothing new to her.
    @ObservationIgnored var decorShown = false
    /// A piece the player just stood on the floor, waiting for the arranging to end before she goes to sniff it.
    @ObservationIgnored var decorNew: String?
    @ObservationIgnored private var sway = true
    @ObservationIgnored private var pins: [BoardPin] = []
    @ObservationIgnored private var partnerNotice = PartnerNoticeMachine.State.away
    @ObservationIgnored let defaults: UserDefaults
    /// A homecoming not told yet: since when this phone was away, and until when the partner's care still counts as
    /// news, as the journal may arrive a little after the app opens.
    @ObservationIgnored private var homecoming: (since: Date, until: Date)?

    /// How long after opening the partner's care, once it arrives, is still told.
    static let homecomingWindow: TimeInterval = 30

    /// `usesStandIn` leaves the real room out (UI tests, where RealityKit can't draw) and gives games a bare one.
    init(usesStandIn: Bool = UserDefaults.standard.bool(forKey: "uitestNoRoom"), catLife: CatLife = CatRoom.catLife,
         defaults: UserDefaults = .standard, keptPicture: RoomKeptPicture = .live) {
        self.usesStandIn = usesStandIn
        // On unless Labs puts the room back on a `RealityView`, which draws every frame the screen offers.
        ownLoop = PerfLabMachine.State.saved(in: defaults).isOn(.ownLoop)
        self.catLife = catLife
        self.defaults = defaults
        self.keptPicture = keptPicture
        (events, emit) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
        let kept = usesStandIn
            ? nil
            : LaunchSignposts.interval("room picture") { keptPicture.load(for: CatCoat.current(in: defaults)) }
        picture = kept.map(RoomPicture.kept)
        coversLaunch = kept != nil
        cover = Self.makeCover(initial: usesStandIn ? .live(wait: 0) : RoomCoverMachine.launch(pictured: kept != nil))
    }

    // MARK: Loading

    /// Builds Mochi's room. Home calls it a beat after it appears, so the launch ends on the backdrop.
    func load() {
        guard home == nil, !usesStandIn else { return }
        SceneTrace.event("home building")
        let room = DioramaScene()
        home = room
        room.pivot.addChild(decorStage.root)
        decorStage.onBaseReady = { [weak room] in
            room?.baseFurnished = true
            SceneTrace.event("home furnished")
        }
        room.flatSurfaces = { [decorStage] in decorStage.flatSurfaces() }
        wire(room)
        showDecor(decor)
        placeMouse()
        if !polaroids.isEmpty || polaroidSlots != MomentWall.freeSlots {
            room.setPolaroids(polaroids, slots: polaroidSlots)
        }
    }

    /// Builds the rooms again with her in the coat now kept: a built room holds her loaded body. For the joiner, whose
    /// Home was built before the pair's cat arrived.
    func coatChanged() {
        guard let built = home else { return }
        // The furniture moves over as it stands, so the base it already told of is not told again.
        let furnished = built.baseFurnished
        SceneTrace.event("rooms rebuilt", "coat")
        // The room as it was stands in, in the old coat, until the new one has drawn.
        let onScreen = cover.state.isOnScreen
        coverLeft()
        defer { if onScreen { coverShown(shown) } }
        CatRoom.forgetMochi()
        for room in [home, city, board].compactMap({ $0 }) { room.stop() }
        home = nil
        city = nil
        board = nil
        load()
        home?.baseFurnished = furnished
        prepare(shown)
    }

    var isStandIn: Bool { usesStandIn }
    var hasHome: Bool { home != nil }
    var hasBoard: Bool { board != nil }
    var isReady: Bool { home?.isReady == true }
    var cityWindowView: CityWindowView? { city?.windowView }

    var current: CatRoom? {
        guard home != nil else { return nil }
        return scene(for: shown)
    }

    func scene(for kind: RoomScene) -> CatRoom? {
        guard let home else { return nil }
        switch kind {
        case .home: return home
        case .city: return city ?? home
        case .board: return board ?? home
        }
    }

    private func wire(_ room: CatRoom) {
        room.onShowcase = { [weak self] label in withAnimation(.snappy(duration: 0.25)) { self?.showcase = label } }
        if !motes { Self.show(motes: false, in: room) }
        room.swaying = sway
        room.pulseSlowdown = Float(governed.pulseSlowdown)
        room.ambientLift = Float(governed.ambientLift)
        if let city = room as? CityRoomScene { city.lampChoice = lampChoice; city.lampsFade = lampsFade }
        perf.lights(in: room)
    }

    /// Brings the scene to what the quality tier asks beyond the Labs switches: the pulse rates, the sun's shadow, the
    /// lights and the bloom.
    func setRendering(_ rendering: RoomRendering) {
        governed = rendering
        for room in [home, city, board].compactMap({ $0 }) {
            room.pulseSlowdown = Float(rendering.pulseSlowdown)
            room.ambientLift = Float(rendering.ambientLift)
        }
        applySwitches()
    }

    /// The player's choice for the Bedroom's lamps, and whether they ease to it.
    func setLights(_ choice: Bool?, fades: Bool) {
        lampChoice = choice
        lampsFade = fades
        city?.lampChoice = choice
        city?.lampsFade = fades
    }

    func applySwitches() {
        var next = labsSwitches
        next.noSunShadow = next.noSunShadow || !governed.sunShadow
        next.fewerLights = next.fewerLights || governed.widestLightOnly
        next.noBloom = next.noBloom || !governed.bloom
        let furnitureChanged =
            next.mergeFurniture != perf.switches.mergeFurniture || next.bakedBlobs != perf.switches.bakedBlobs
        let meshesChanged = next.fullMeshes != perf.switches.fullMeshes
        guard perf.set(next) else { return }
        for room in [home, city, board].compactMap({ $0 }) { perf.lights(in: room) }
        if meshesChanged {
            // A merged copy of the furniture holds the old geometry: split it, and it builds again from the new.
            #if DEBUG || LABS_YES
            FurnitureMerge.split(decorStage.root)
            if let city { FurnitureMerge.split(city.decorStage.root) }
            #endif
            for room in [home, city, board].compactMap({ $0 }) { perf.meshes(in: room) }
        }
        #if DEBUG || LABS_YES
        if furnitureChanged || meshesChanged { perfDecorChanged() }
        #endif
    }

    // MARK: Quiet

    /// A finger went down on the room or came up.
    func fingerMoved(_ down: Bool) {
        fingerDown = down
        lastTouch = ProcessInfo.processInfo.systemUptime
    }

    /// The room came on screen or left it: either way the player is here, so it is not a room nobody touches.
    func looked() { lastTouch = ProcessInfo.processInfo.systemUptime }

    /// What the quality governor reads: seconds since a finger touched the room or anything in it moved, and whether a
    /// change of look now would be seen as a hitch (a drag, a game's first seconds, the pieces being arranged).
    func quiet(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> (idle: TimeInterval, busy: Bool) {
        if current?.isActive == true { lastMoved = now }
        let gameBegan = game != nil && gameStarted.map { now - $0 < Self.gameGrace } == true
        let dragging = fingerDown && now - lastTouch < Self.dragGrace
        return (now - max(lastTouch, lastMoved), dragging || gameBegan || decor.isArranging)
    }

    /// Seconds a game's first moments are held at the look it began with.
    static let gameGrace: TimeInterval = 10
    /// A finger is taken as lifted after this long even if its gesture never said so (a cancelled one does not).
    static let dragGrace: TimeInterval = 30

    /// Lets every room sway and pulse, or holds it still.
    func setSway(_ on: Bool) {
        guard on != sway else { return }
        sway = on
        for room in [home, city, board].compactMap({ $0 }) { room.swaying = on }
    }

    /// Shows or hides the dust motes in every room, those built now and those built later.
    func showMotes(_ on: Bool) {
        guard on != motes else { return }
        motes = on
        for room in [home, city, board].compactMap({ $0 }) { Self.show(motes: on, in: room) }
    }

    /// A disabled emitter is not simulated, where one left on is stepped every frame the room is drawn.
    private static func show(motes on: Bool, in room: CatRoom) {
        func visit(_ entity: Entity) {
            if entity.components.has(ParticleEmitterComponent.self) { entity.isEnabled = on }
            entity.children.forEach(visit)
        }
        visit(room.root)
    }

    // MARK: Showing a room

    /// Makes `target` the room that is driven, stopping the one before it. A room is built on first use, unless
    /// `prepare` built it before, and kept: building the City on the main thread costs a switch its frames, and
    /// a stopped room only holds memory.
    func show(_ target: RoomScene) {
        guard target != shown else { return }
        SceneTrace.event("room shown", "\(target)")
        scene(for: shown)?.stop()
        prepare(target)
        shown = target
    }

    /// Builds `target` without showing it, for a moment when the room is off screen and a dropped frame can't be
    /// seen, so the first switch to it only shows it.
    func prepare(_ target: RoomScene) {
        guard home != nil else { return }
        switch target {
        case .home: break
        case .board:
            if board == nil {
                SceneTrace.event("board building")
                board = makeBoard()
            }
        case .city:
            if city == nil {
                SceneTrace.event("city building")
                let built = CityRoomScene()
                wire(built)
                city = built
                built.arrange(decor)
                placeMouse()
                SceneTrace.event("city built")
            }
        }
    }

    func perfShown(_ kind: RoomKind) {
        guard let current else { return }
        OurioPerf.shown(current, kind: kind)
        if kind == .home, game == nil, let game = OurioPerf.game() { play(game) }
    }

    func stop() { current?.stop() }

    // MARK: What the room shows

    func setPolaroids(_ images: [UIImage], slots: Int) {
        polaroids = images
        polaroidSlots = slots
        home?.setPolaroids(images, slots: slots)
    }

    func setPins(_ pins: [BoardPin]) {
        self.pins = pins
        board?.setPins(pins)
    }

    private func makeBoard() -> BoardRoomScene {
        let room = BoardRoomScene()
        wire(room)
        room.onOpen = { [emit] in emit.yield(.pinOpened($0)) }
        room.onDraw = { [emit] in emit.yield(.drawAsked) }
        room.setPins(pins)
        return room
    }

    func petted() { emit.yield(.catPetted) }

    func decorTouched(_ gesture: DecorGesture) { emit.yield(.decor(gesture)) }

    func careAsked() { emit.yield(.careAsked) }

    /// The partner's phone opened the app: the cat perks up and glances off toward the door.
    func partnerSeen(here: Bool, visible: Bool) {
        let (next, outputs) = PartnerNoticeMachine.transition(partnerNotice, .input(partnerHere: here, visible: visible))
        partnerNotice = next
        for output in outputs {
            switch output {
            case .notice: current?.director?.partnerArrived()
            }
        }
    }

    // MARK: The pair's cat

    /// Raises the pair's cat from its room through `client`, or this phone's own with nil.
    func connectCat(_ client: CatEventsClient?, pair: CatPair?) async {
        await catLife.connect(client, pair: pair)
        tellHomecoming()
    }

    func pronounsChosen() { catLife.pronounsChosen() }

    func nameChosen() { catLife.nameChosen() }

    func syncCat() async {
        await catLife.sync()
        tellHomecoming()
    }

    /// True while something still waits on the network.
    func flushCat() async -> Bool { await catLife.flush() }

    func catEntryArrived(_ entry: CatEntry) {
        catLife.received(entry)
        tellHomecoming()
    }

    /// Opening after `CatDirector.greetAfter` away is a homecoming, read before her greeting moves the mark.
    func cameHome(now: Date = .now) {
        guard let last = CatDirector.lastSeen(in: defaults), now.timeIntervalSince(last) >= CatDirector.greetAfter
        else { return }
        homecoming = (last, now.addingTimeInterval(Self.homecomingWindow))
    }

    /// Tells what the partner did while this phone was away, once, if it has arrived in time.
    func tellHomecoming(now: Date = .now) {
        guard let homecoming else { return }
        guard now <= homecoming.until else {
            self.homecoming = nil
            return
        }
        let care = catLife.partnerCare(since: homecoming.since)
        guard !care.isEmpty else { return }
        self.homecoming = nil
        emit.yield(.partnerCared(care))
    }

    /// The journal entry a room socket resumes after; nil follows none.
    var lastCatSeq: Int? { catLife.lastSeq }

    func clearShowcase() { showcase = nil }

    // MARK: RoomControlling

    func purr() {
        petPulse += 1
        current?.purr()
    }

    func feed() { current?.director?.feed() }

    func appOpened() {
        cameHome()
        tellHomecoming()
        current?.appOpened()
    }

    func playAll() { current?.playAll() }

    func play(_ game: MiniGame) {
        gameStarted = ProcessInfo.processInfo.systemUptime
        scenery = GameScenery.start(game)
        SceneTrace.event("game began", "\(game) corner \(scenery.isCorner)")
        if scenery.isCorner, !usesStandIn {
            corner = TabletopRoom(scenery: scenery, kitchen: kitchenOrder?.owned)
        }
        withAnimation(.easeInOut(duration: 0.25)) { self.game = game }
    }

    func cook(_ order: KitchenOrder) {
        kitchenOrder = order
        switch order.visit {
        case .cook: play(.cook)
        case .taste: play(.taste)
        }
    }

    func kitchen(_ reply: KitchenReply) { kitchenListener?(reply) }

    /// The corner's game hears the table's answers through this, until the game ends.
    func listenToKitchen(_ listener: @escaping (KitchenReply) -> Void) { kitchenListener = listener }

    func endGame() {
        SceneTrace.event("game ended")
        if let corner, let room = current { corner.leave(to: room) }
        withAnimation(.easeInOut(duration: 0.25)) { game = nil }
        corner = nil
        kitchenOrder = nil
        kitchenListener = nil
    }

    /// True while the game is played in a corner of its own, not in the room.
    var playsInCorner: Bool { scenery.isCorner && !usesStandIn }

    /// The room a game in the room itself is played in.
    var gameRoom: CatRoom? { current ?? (usesStandIn ? standIn : nil) }

    // MARK: Status

    /// Reads her status now and then once a second, until cancelled.
    func watchStatus() async {
        while !Task.isCancelled {
            refreshStatus()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func refreshStatus() {
        tellMischiefSpots()
        let director = current?.director
        let next = CatStatus(rounding: director?.needs, mind: director?.mind, about: director?.about)
        if next != status { status = next }
        publishNeeds(director?.needs)
    }

    /// Hands her needs to the widgets, which reload only when what she asks for changes.
    private func publishNeeds(_ needs: PetNeeds?) {
        guard let needs else { return }
        let glance = CatNeedsGlance(full: needs.full, rested: needs.rested, loved: needs.loved,
                                    playful: needs.playful, lowBelow: LifeConfig.standard.lowBelow, savedAt: .now)
        guard glance.differsForWidgets(from: publishedNeeds) else { return }
        publishedNeeds = glance
        glance.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
