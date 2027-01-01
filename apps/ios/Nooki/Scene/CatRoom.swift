import DecorInterface
import Design
import MomentsInterface
import WidgetInterface
import WidgetUI
import Pet
import RealityKit
import RoomInterface
import SwiftUI
import UsInterface

class CatRoom {
    /// With no `seconds` a step lasts until she stops moving.
    struct ShowcaseStep {
        let label: String
        let seconds: Float?
        let start: () -> Void
        var end: () -> Void = {}
    }

    let root = Entity()
    /// Rotated by the user's drag; everything visible hangs off it.
    let pivot = Entity()
    var onShowcase: ((String?) -> Void)?
    /// While set the room neither animates nor draws, though it stays attached to its view.
    var paused = false {
        didSet {
            root.isEnabled = !paused
            if oldValue, !paused, subscription != nil { claimCat() }
        }
    }
    var isPlayingGame = false
    /// Last say on where the camera goes each frame, given the dt and the pose the room's own camera works out. A game
    /// frames itself here, so no other writer of the pose can undo it.
    var cameraAdjust: ((Float, CameraPose) -> CameraPose)?
    /// Screen point to world point on a plane (a transform whose Y axis is its normal); set by the view that draws
    /// the room, for the arranging of its pieces.
    var unprojector: ((CGPoint, simd_float4x4) -> SIMD3<Float>?)?
    /// The floor she cannot cross, which her walks between destinations go around.
    var avoid: Occupancy? {
        didSet { walker?.avoid = avoid }
    }

    /// The flat pieces lying on the floor now (rugs), which what rests on the floor rests on top of.
    var flatSurfaces: () -> [FlatSurface] = { [] }

    /// How far above the surface under her this room stands her origin, on the floor and on every seat. Her one
    /// body's soles end at its origin in every pose it rests in (`CatContactTests`), so it is drawn this much lower,
    /// onto the surface; her released bodies keep their place.
    var catLift: Float { 0 }

    private(set) var catGroup = Entity()
    private var catBody = Entity()
    private var squashGate = ChangeGate<SIMD3<Float>>()
    private var catModel = Entity()
    private(set) var walker: CatWalker?
    private var contactShadow: CatContactShadow?
    private var flatsUnder: (at: SIMD2<Float>, flats: [FlatSurface])?
    /// How far she is raised onto the rug under her, eased so stepping on and off its edge is no jump.
    private var rugRaise: Float = 0
    /// Her sitting and standing bodies dissolve into each other instead of one replacing the other in a frame.
    var softSwap = false {
        didSet { walker?.dissolve = softSwap ? 0.2 : 0 }
    }
    private var watch = CatWatch()
    private(set) var director: CatDirector?
    /// The pair's journal once paired; `RoomController` connects it.
    static let catLife = CatLife()
    static let catAnalytics: CatAnalytics = NoCatAnalytics()
    /// Height above the cat's origin where the speech bubble anchors.
    private var catHeadTop: Float = 0.12
    var iblReceiver: ImageBasedLightReceiverComponent?

    private(set) var time: Float = 0
    /// Seconds the latest frame took, for what follows the room on screen.
    private(set) var frameTime: Float = 0
    private(set) var frame = 0
    /// Whether the room turns a little under the sun and its lights pulse; off, they hold where they are.
    var swaying = true
    /// How many times longer the lights wait between pulses; the quality tier sets it.
    var pulseSlowdown: Float = 1
    private var sway = SwayEnvelope()
    private var turned: simd_quatf?
    private var redraw = RedrawWindow()
    private var touchedAt: Float = -10
    /// Whether the room is swaying, or still easing to rest.
    var isSwaying: Bool { sway.strength > 0 }
    /// Whether anything moves that a higher frame rate would show: she walks, a finger is down or just was, a showcase
    /// or game plays, or the room is still easing to rest.
    var isActive: Bool {
        isSwaying || walker?.moving == true || time - touchedAt < 1 || isShowcasing || isPlayingGame
    }
    private var yaw: Float = 0
    private var targetYaw: Float = 0
    private var purrStart: Float = -10
    private var subscription: EventSubscription?
    private var showcase: [ShowcaseStep] = []
    private var showcaseTime: Float = 0
    private var wandered = false

    init() {
        root.addChild(pivot)
    }

    // MARK: - Interaction

    var currentYaw: Float { targetYaw }
    var settledYaw: Float { yaw }
    /// Mochi's head in pivot space.
    var catFocus: SIMD3<Float> { catGroup.position + [0, catHeadTop * 0.55, 0] }
    var isShowcasing: Bool { !showcase.isEmpty }

    struct Framing {
        var target: SIMD3<Float> = [-0.02, 0.2, 0.02]
        var direction: SIMD3<Float> = simd_normalize(SIMD3<Float>(1, 0.82, 1))
        var far: Float = 7.0
        var near: Float = 2.6
        /// A taller screen's extra height goes above the room (`RoomFit.drop`); a game's table stays centred.
        var keepsFloorDown = true
    }
    var framing: Framing { Framing() }
    var yawLimit: Float { 0.75 }
    var focusDistance: Float { 0.8 }

    /// Draws the room again for a moment though nothing in it moves, for a view that has just grown back to full size.
    func redrawSoon() { redraw.open(at: time) }

    func setYaw(_ value: Float) {
        targetYaw = min(max(value, -yawLimit), yawLimit)
        touchedAt = time
    }

    func isCat(_ entity: Entity) -> Bool {
        var node: Entity? = entity
        while let n = node {
            if n === catGroup { return true }
            node = n.parent
        }
        return false
    }

    /// Nil for the whole room; `onFocusChange` hears every change.
    private(set) var focusedPhoto: Entity?
    var onFocusChange: ((Bool) -> Void)?
    private var focusedAt: Float = 0

    /// `photo` is a plane facing +z, centred on its origin.
    func focus(on photo: Entity) {
        focusedPhoto = photo
        focusedAt = time
        onFocusChange?(true)
    }

    /// Ignored right after focusing, so the double tap that focused doesn't also undo it.
    func unfocusPhoto() {
        guard focusedPhoto != nil, time - focusedAt > 0.4 else { return }
        focusedPhoto = nil
        onFocusChange?(false)
    }

    /// In world space.
    var photoPose: (center: SIMD3<Float>, normal: SIMD3<Float>)? {
        guard let photo = focusedPhoto else { return nil }
        return (photo.position(relativeTo: nil), simd_normalize(photo.convert(direction: [0, 0, 1], to: nil)))
    }

    func tapped(_ entity: Entity) {}

    /// Room units from her within which a tap on the floor beside her startles her, and within which it is on her.
    private static let startleReach: ClosedRange<Float> = 0.06...0.25

    /// A tap at a screen point: on the floor beside her, not on her, it may startle her.
    func tapped(at point: CGPoint) {
        guard let walker, let director, let unprojector else { return }
        var floor = matrix_identity_float4x4
        floor.columns.3 = SIMD4(0, walker.ground, 0, 1)
        guard let hit = unprojector(point, pivot.transformMatrix(relativeTo: nil) * floor) else { return }
        let at = pivot.convert(position: hit, from: nil)
        let distance = simd_distance(SIMD2(at.x, at.z), SIMD2(walker.at.x, walker.at.z))
        guard Self.startleReach.contains(distance) else { return }
        director.startled()
    }
    func doubleTapped(_ entity: Entity) {}

    static func tappable(_ entity: Entity, size: SIMD3<Float>, at center: SIMD3<Float>) {
        entity.components.set(CollisionComponent(shapes: [.generateBox(size: size).offsetBy(translation: center)]))
        entity.components.set(InputTargetComponent())
    }

    func purr() {
        purrStart = time
        walker?.pet()
        director?.petted()
    }

    func appOpened() {
        director?.appOpened()
    }

    /// Besides her bed; a room with a route offers its far end.
    var catSpots: [NookiSpot: CatWalker.Destination] {
        walker?.main.map { [.tree: $0] } ?? [:]
    }

    /// A round obstacle her walks go around, in the pivot's floor plane.
    var catKeepOut: (center: SIMD2<Float>, radius: Float)? { nil }

    /// In the pivot's space, along the floor.
    private var cameraDirection: SIMD3<Float> {
        var d = simd_quatf.y(-yaw).act(framing.direction)
        d.y = 0
        return simd_normalize(d)
    }

    /// `offset` is points from her head on screen; nil stops her.
    func follow(_ offset: CGSize?) {
        walker?.follow(offset.map { SIMD2<Float>(Float($0.width), Float($0.height)) / 400 })
        if offset != nil { touchedAt = time }
    }

    /// Hands the frame time to `beforeProjecting` first (the camera follows `settledYaw`), then reports where the
    /// spot above Mochi's head lands on screen. `viewer` is the camera.
    func start(on surface: any RoomSurface, viewer: Entity, beforeProjecting: @escaping (Float) -> Void,
               onFrame: @escaping (CGPoint?) -> Void) {
        if Self.takesCat(paused: paused) { claimCat() }
        subscription?.cancel()
        subscription = surface.updates { [weak self] event in
            guard let self, !paused else { return }
            let dt = Float(event.deltaTime)
            frameTime = dt
            walker?.watch(catModel.convert(position: viewer.position(relativeTo: nil), from: nil))
            tick(dt)
            beforeProjecting(dt)
            let anchor = catGroup.position(relativeTo: nil) + [0, catHeadTop, 0]
            onFrame(walker == nil ? nil : surface.project(anchor))
        }
    }

    /// A paused room is held under a game played in a corner, or is an empty stand-in while the app is not in front;
    /// either way the cat is drawn somewhere else, and a room that took her on starting would empty that one.
    static func takesCat(paused: Bool) -> Bool { !paused }

    private func claimCat() {
        Self.shown = self
        adoptCat()
    }

    /// Also ends any showcase.
    func stop() {
        if Self.shown === self { Self.shown = nil }
        subscription?.cancel()
        subscription = nil
        guard let step = showcase.first else { return }
        step.end()
        showcase = []
        walker?.wandering = wandered
        onShowcase?(nil)
    }

    /// Rooms add their own motion after calling this.
    func tick(_ dt: Float) {
        time += dt
        frame += 1
        let t = time

        yaw += (targetYaw - yaw) * min(1, dt * 8)
        sway.update(dt: dt, active: walker?.moving == true || t - touchedAt < 1 || isShowcasing,
                    enabled: swaying && !isPlayingGame)
        // Setting an orientation, even the same one, makes every entity under it move; a still room sets none.
        let turn = simd_quatf.y(yaw + 0.035 * sway.strength * sin(t * 0.35))
        if redraw.writes(at: t, changed: turn != turned) {
            turned = turn
            pivot.orientation = turn
        }

        director?.paused = isShowcasing || isPlayingGame
        director?.update(dt)
        walker?.update(dt)
        keepCatInView(dt)
        lookUpFlats()
        standOnRug(dt)
        placeContactShadow()

        // A quick squash-and-stretch after a tap while her mesh is still loading; posed, she leans into the pet
        // instead, and breathes on her own skeleton.
        let p = t - purrStart
        let bounce: Float = p < 0.7 && walker?.standing.entity == nil ? sin(p / 0.7 * .pi * 3) * (1 - p / 0.7) * 0.12 : 0
        let squash: SIMD3<Float> = [1 + 0.4 * bounce, 1 - bounce, 1 + 0.4 * bounce]
        if squashGate.passes(squash) {
            catBody.scale = squash
            SceneWrites.note(.catBodyScale)
        }

        advanceShowcase(dt)
    }

    // MARK: - Mochi

    /// Called once she is built, for a room whose furniture may already stand elsewhere.
    func catBuilt() {}

    /// Mochi sitting at `at` facing `rests.last`; with a route she walks between its ends, `rests` her yaws at each.
    /// Splats where the GPU draws them, else meshes of the same splats (Cat.usdz, CatStanding.usdz); loaded once in
    /// the background and shared by the rooms (see `adoptCat`).
    func buildCat(at: SIMD3<Float>, rests: [Float], route: [CatWalker.Waypoint] = [], scale: Float, wandering: Bool) {
        Task {
            let mochi: Mochi
            do {
                mochi = try await Self.loadMochi()
            } catch {
                print("Cat rig failed to load: \(error)")
                return
            }
            // The group stands at the standing splat's origin; the seated one sits `mount` from it.
            let origin = route.last?.at ?? at - simd_quatf.y(rests[rests.count - 1]).act(mochi.seated.mount * scale)
            catGroup = pivot.group(at: origin)
            catBody = catGroup.group()
            catModel = catBody.group()
            catModel.scale = .init(repeating: scale)
            catModel.position = [0, mochi.one == nil ? 0 : -catLift, 0]

            // One generous hit box over the cat is easier to tap than her exact shape.
            catGroup.components.set(CollisionComponent(shapes: [
                .generateBox(size: [0.3, 0.24, 0.3]).offsetBy(translation: [0, 0.065, 0])
            ]))
            catGroup.components.set(InputTargetComponent())

            let walker = CatWalker(group: catGroup, standing: mochi.standing, seated: mochi.seated, bodies: Self.bodies,
                                   one: mochi.one, holdBodies: mochi.holds, scale: scale, rests: rests, route: route,
                                   wandering: wandering)
            walker.keepOut = catKeepOut
            walker.dissolve = softSwap ? 0.2 : 0
            walker.needsBody = { Self.needBody($0) }
            Self.rooms.add(self)
            walker.avoid = avoid
            self.walker = walker
            // `-uitestNoCat YES`: her skinned meshes update a GPU buffer every frame, which CI's virtual GPU does not
            // survive for long (GPU execution error 4, then "Connection to SimMetalHost was lost"); the tests that
            // pass it drive Decorate, which needs the furniture drawn and touchable, not her.
            if UserDefaults.standard.bool(forKey: "uitestNoCat") { catGroup.isEnabled = false }
            addContactShadow(scale: scale)
            defer { catBuilt() }
            director = CatDirector(walker: walker, spots: catSpots, source: Self.catLife, analytics: Self.catAnalytics,
                                   cameraDirection: { [unowned self] in cameraDirection })
            director?.appOpened()
            #if DEBUG || LABS_YES
            if let script = UserDefaults.standard.string(forKey: "catPoseScript") { director?.play(poseScript: script) }
            #endif
            catHeadTop = 0.3 * scale
            if subscription != nil { adoptCat() }
            OurioPerf.catPlaced()
        }
    }

    /// Only under her splats: her meshes cast RealityKit's grounding shadow. `-catContactShadow YES` lays it under
    /// her meshes too, for the Simulator, which draws no splats, to show it.
    private func addContactShadow(scale: Float) {
        contactShadow?.entity.removeFromParent()
        contactShadow = nil
        let forced = UserDefaults.standard.bool(forKey: "catContactShadow")
        guard SplatLoader.isSupported || forced, let shadow = CatContactShadow(scale: scale) else { return }
        if let iblReceiver { shadow.entity.components.set(iblReceiver) }
        pivot.addChild(shadow.entity)
        contactShadow = shadow
    }

    /// The rugs under her are looked up again only once she has moved off where they were last looked up.
    private static let flatsReach: Float = 0.01

    private func lookUpFlats() {
        guard let walker else { return }
        let flat = SIMD2(walker.at.x, walker.at.z)
        let isNear = flatsUnder.map { simd_distance($0.at, flat) < Self.flatsReach } ?? false
        if !isNear { flatsUnder = (flat, flatSurfaces()) }
    }

    /// How fast `rugRaise` follows the rug's height, per second: about a step's time to climb its edge.
    private static let rugRaiseRate: Float = 12
    /// Closer than this, a tenth of a millimetre, it takes the rug's height, so a still cat writes no position.
    private static let rugRaiseSnap: Float = 0.0001

    /// The walker keeps her on the floor; a rug's top is a centimetre or so above it, and her paws would sink into
    /// its pile. Her model is raised by the height of the flat piece under her over what she stands on.
    private func standOnRug(_ dt: Float) {
        guard let walker else { return }
        let beneath = walker.ground - catLift
        let surface = Float(FlatSurface.height(
            atX: Double(walker.at.x), z: Double(walker.at.z), floor: Double(beneath), over: flatsUnder?.flats ?? []))
        let target = surface - beneath
        rugRaise += (target - rugRaise) * min(1, dt * Self.rugRaiseRate)
        if abs(target - rugRaise) < Self.rugRaiseSnap { rugRaise = target }
        let base: Float = walker.one == nil ? 0 : -catLift
        let y = base + rugRaise
        if catModel.position.y != y { catModel.position.y = y }
    }

    private func placeContactShadow() {
        guard var shadow = contactShadow, let walker else { return }
        let shown = catGroup.isEnabled && catGroup.parent != nil
        if shadow.entity.isEnabled != shown { shadow.entity.isEnabled = shown }
        guard shown else { return }
        let at = walker.at
        let placement = CatContactShadow.placement(
            at: at, ground: walker.ground, standing: catLift, flats: flatsUnder?.flats ?? [])
        shadow.update(at: at, heading: walker.heading, placement: placement)
        contactShadow = shadow
    }

    /// Reloads her for the next room built, after her coat changed.
    static func forgetMochi() {
        mochi = nil
        for load in bodyLoads.values { load.cancel() }
        bodyLoads = [:]
        bodies = [:]
        rooms.removeAllObjects()
    }

    private struct Mochi {
        let standing: CatRig
        let seated: CatRig
        /// The body she rests and walks in, in place of the seated and lying splats; nil when Labs turns it off or
        /// it failed to load.
        let one: CatOneBody?
        /// Whether the seated and lying splats draw her while her one body holds their poses (Labs).
        let holds: Bool
    }

    /// The one-body cat: MochiOne.ply, .rig.json and .skin, its `MochiOne.<from>_to_<to>.clip.json` clips, and
    /// MochiOne.usdz where splats aren't drawn.
    private static let oneBodyName = "MochiOne"

    /// Her one body unless Labs turns it off or the app lacks it; nil keeps her body per pose.
    private static func loadOneBody(drawn: Bool) async -> CatOneBody? {
        guard AppSettings.oneBody else { return nil }
        let name = oneBodyName
        do {
            let file = try await Task.detached {
                // Grey reads the original files from the app; another coat reads its recoloured copy (CatCoat.bundle).
                // A coat made for other splats than the shipped ones (a body copied in without its coats) leaves her
                // grey rather than without her one body.
                let coat: Bundle
                do {
                    coat = try drawn ? CatCoat.current().bundle(poses: [name]) : .main
                } catch CatCoat.Failure.mismatch(let file) {
                    print("\(file) doesn't fit \(name); the grey coat is used")
                    coat = .main
                }
                // Never thinned (`SplatDetail`), unlike her bodies per pose: her fur is many small splats on the mesh's
                // triangles, the very ones a cut takes first, and with them gone and the rest grown her outline turns
                // fuzzy and her coat coarse and see-through, plain once the room is pinched in close. Heat and Low Power
                // Mode still lighten the room around her (`RoomQualityPlan`).
                return try CatOneBody.Files(named: name, drawn: drawn, in: coat)
            }.value
            let one = try CatOneBody(file)
            if !drawn {
                let model = try await Entity(named: name, in: .main)
                await CatCoat.current().dress(model, model: name)
                try one.wear(model)
            }
            return one
        } catch {
            print("\(name) failed to load, so the cat keeps a body per pose: \(error)")
            return nil
        }
    }

    /// Her lying bodies where splats are drawn (the meshes have none), shared by every room's walker like her other
    /// rigs, loaded with her and kept. Without one she lies down on the standing splat with its legs folded under
    /// her, which looks wrong, so `needBody` only stands in when one failed to load at launch.
    private static var bodies: [NookiRestPose: CatRig] = [:]
    private static var bodyLoads: [NookiRestPose: Task<Void, Never>] = [:]
    private static let bodyFiles: [NookiRestPose: String] = [.loaf: "MochiLoaf", .sleep: "MochiSleep"]
    /// Rooms with a walker, and the one on screen, which holds her entities.
    private static let rooms = NSHashTable<CatRoom>.weakObjects()
    private static weak var shown: CatRoom?
    private static var catShadows = true

    private static func needBody(_ pose: NookiRestPose) {
        guard SplatLoader.isSupported, bodies[pose] == nil, bodyLoads[pose] == nil, let name = bodyFiles[pose] else { return }
        bodyLoads[pose] = Task {
            // A failed load stays in `bodyLoads`, so she lies on the standing splat instead of retrying every rest.
            do {
                let file = try await Task.detached {
                    try CatRig.Files(named: name, drawn: true, in: CatCoat.current().bundle(poses: [name]))
                        .reduced(to: SplatDetail.chosen())
                }.value
                guard !Task.isCancelled else { return }
                let rig = try CatRig(file)
                if let entity = rig.entity {
                    entity.isEnabled = false
                    castShadow(entity, catShadows)
                }
                bodies[pose] = rig
                bodyLoads[pose] = nil
                for room in rooms.allObjects { room.walker?.setBody(pose, rig) }
                shown?.adoptCat()
            } catch {
                print("\(name) failed to load: \(error)")
            }
        }
    }

    private static func castShadow(_ entity: Entity, _ isOn: Bool = true) {
        entity.components.set(GroundingShadowComponent(castsShadow: isOn))
        entity.forEachDescendant { $0.components.set(GroundingShadowComponent(castsShadow: isOn)) }
    }

    /// For a perf run's `cost` step.
    func setCatShadow(_ isOn: Bool) {
        Self.catShadows = isOn
        guard let walker else { return }
        for entity in walker.entities {
            Self.castShadow(entity, isOn)
        }
    }

    private static var mochi: Task<Mochi, any Error>?

    private static func loadMochi() async throws -> Mochi {
        if let mochi { return try await mochi.value }
        let task = Task {
            let drawn = SplatLoader.isSupported
            let one = await loadOneBody(drawn: drawn)
            // Pose splats hold her only where her one body says where each lies over it (`MochiOne.holds.json`).
            let holds = drawn && one?.holds.isEmpty == false && AppSettings.holdBodies
            // With her one body the seated splat only lends its skeleton's measures, unless it holds her sitting. Nor
            // is the standing one drawn once her one body has a clip for everything she does standing.
            let seatedDrawn = drawn && (one == nil || holds)
            let standingDrawn = drawn && one?.standsAlone != true
            let files = try await Task.detached {
                // Grey reads the original files from the app; another coat reads its recoloured copy (CatCoat.bundle).
                let coat = try drawn ? CatCoat.current().bundle(poses: ["MochiStanding", "Mochi"]) : .main
                let detail = SplatDetail.chosen()
                return (try CatRig.Files(named: "MochiStanding", drawn: standingDrawn, in: coat).reduced(to: detail),
                        try CatRig.Files(named: "Mochi", drawn: seatedDrawn, in: coat).reduced(to: detail))
            }.value
            let standing = try CatRig(files.0), seated = try CatRig(files.1)
            if !drawn {
                let meshes: [(CatRig, String)] = if let one {
                    one.standsAlone ? [] : [(standing, "CatStanding")]
                } else {
                    [(seated, "Cat"), (standing, "CatStanding")]
                }
                for (rig, file) in meshes {
                    do {
                        let model = try await Entity(named: file, in: .main)
                        await CatCoat.current().dress(model, model: file)
                        try rig.wear(model)
                    } catch {
                        print("\(file) failed to load: \(error)")
                    }
                }
            }
            for entity in [standing.entity, seated.entity, one?.entity].compactMap({ $0 }) { castShadow(entity) }
            // Her loaf and sleep come with her, so she never lies down before her lying body is there.
            // With her one body, only those it holds (Labs) or has no clips to; it draws the rest.
            let lyingDrawn = bodyFiles.filter { pose, _ in
                one.map { holds || !$0.canGo(to: pose.rawValue, from: CatOneBody.home) } ?? true
            }
            if drawn {
                for (pose, name) in lyingDrawn where bodies[pose] == nil {
                    do {
                        let file = try await Task.detached {
                            try CatRig.Files(named: name, drawn: true, in: CatCoat.current().bundle(poses: [name]))
                                .reduced(to: SplatDetail.chosen())
                        }.value
                        let rig = try CatRig(file)
                        if let entity = rig.entity {
                            entity.isEnabled = false
                            castShadow(entity, catShadows)
                        }
                        bodies[pose] = rig
                    } catch {
                        print("\(name) failed to load: \(error)")
                    }
                }
            }
            return Mochi(standing: standing, seated: seated, one: one, holds: holds)
        }
        mochi = task
        return try await task.value
    }

    /// Whether any of her splats is drawn by this room.
    private var catIsDrawn: Bool {
        guard let walker, root.scene != nil else { return true }
        return walker.entities.contains { $0.isActive && $0.parent === catModel }
    }

    /// Rigs are lent between rooms, so a room that was left without handing her back, a pose that left every splat
    /// disabled or a position that is no number would leave an empty room; she is put back where the room shows her.
    private func keepCatInView(_ dt: Float) {
        guard let walker, Self.shown == nil || Self.shown === self else { return }
        switch watch.update(Double(dt), at: walker.at, isDrawn: catIsDrawn) {
        case .fine: break
        case .showAgain:
            adoptCat()
            director?.noteReset("shown again")
        case .snapHome:
            let from = walker.at
            walker.snapHome()
            adoptCat()
            director?.noteReset("sent home from \(from)")
        }
    }

    /// Lit by this room's ambient light and posed as this room's walker last left her.
    func adoptCat() {
        guard let walker else { return }
        for entity in walker.entities {
            guard entity.parent !== catModel else { continue }
            catModel.addChild(entity)
            if let iblReceiver {
                entity.components.set(iblReceiver)
                entity.forEachDescendant { $0.components.set(iblReceiver) }
            }
        }
        walker.show()
    }

    /// Warm dust motes rising through a 1.3 x 0.9 x 1.3 box.
    func buildMotes() {
        let emitter = pivot.group(at: [0, 0.45, 0])
        var p = ParticleEmitterComponent()
        p.emitterShape = .box
        p.emitterShapeSize = [1.3, 0.9, 1.3]
        p.birthLocation = .volume
        p.speed = 0.01
        p.mainEmitter.birthRate = 14
        p.mainEmitter.lifeSpan = 5
        p.mainEmitter.size = 0.007
        p.mainEmitter.color = .constant(.single(UIColor(hex: 0xFFD58A)))
        p.mainEmitter.blendMode = .additive
        p.mainEmitter.opacityCurve = .gradualFadeInOut
        p.mainEmitter.acceleration = [0, 0.004, 0]
        p.mainEmitter.isLightingEnabled = false
        emitter.components.set(p)
    }

    // MARK: - Lighting

    private var ambientSource: Entity?
    private var liftApplied: Float = 0
    /// Stops of ambient light added on top of what the room sets, to make up for the glow pass being off.
    var ambientLift: Float = 0 {
        didSet { if ambientLift != oldValue { liftAmbient() } }
    }

    /// Brings the ambient light's exponent to the lift; `reset` when the room has just written an exponent of its own.
    func liftAmbient(reset: Bool = false) {
        guard let source = ambientSource, var light = source.components[ImageBasedLightComponent.self] else { return }
        if reset { liftApplied = 0 }
        light.intensityExponent += ambientLift - liftApplied
        liftApplied = ambientLift
        source.components.set(light)
    }

    /// Lights everything built so far with `ibl`; parts added later set `iblReceiver` on themselves.
    func receiveAmbient(from ibl: Entity) {
        ambientSource = ibl
        root.addChild(ibl)
        let receiver = ImageBasedLightReceiverComponent(imageBasedLight: ibl)
        iblReceiver = receiver
        pivot.forEachDescendant { $0.components.set(receiver) }
    }

    /// The soft shadow under the furniture and along the wall feet, baked into one image (`Resources/RoomBake`) and laid
    /// on the floor: unlit and alpha-blended, so it costs no light and no shadow pass. The rectangle is the floor it covers, the
    /// image's top at `z0`, the back wall.
    func addContactShadow(named name: String, x0: Float, z0: Float, x1: Float, z1: Float, y: Float) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "webp"),
            let image = UIImage(contentsOfFile: url.path)?.cgImage,
            let texture = try? TextureResource(image: image, options: .init(semantic: .color))
        else { return }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        let decal = ModelEntity(mesh: .generatePlane(width: x1 - x0, depth: z1 - z0), materials: [material])
        decal.position = [(x0 + x1) / 2, y, (z0 + z1) / 2]
        pivot.addChild(decal)
    }

    /// The sun's shadow map is a fixed box in the sun's own frame, around the room it looks at from 2 to 3 m away; the
    /// scale is half the box's side in metres (at 1 the low sun's map ends halfway up the Bedroom's wall). An automatic
    /// projection is refitted every frame something in view moves (she breathes, a mote rises), and each refit lays the
    /// map's texels on the room afresh, so thin shadows like the lamp's stem shimmer on a phone.
    static let sunShadowProjection = DirectionalLightComponent.Shadow.ShadowProjectionType.fixed(
        zNear: 0.5, zFar: 4.5, orthographicScale: 2)

    static func castShadow(_ sun: Entity) {
        var shadow = DirectionalLightComponent.Shadow()
        shadow.shadowProjection = sunShadowProjection
        shadow.depthBias = 2
        sun.components.set(shadow)
    }

    /// Bloom is iOS 27 only. The threshold sits above the lit walls so only emissive bulbs, flame and window halo
    /// glow. The compiler check lets Xcode 26 (the perf runs' image), whose SDK has no bloom, build the app.
    func addBloom() {
        #if compiler(>=6.4)
        guard #available(iOS 27, *) else { return }
        var bloom = BloomOptionsComponent()
        bloom.strength = 0.35
        bloom.threshold = 1.1
        root.components.set(BloomComponent(scope: .unbounded))
        root.components.set(bloom)
        #endif
    }

    /// A 64 x 32 vertical gradient for a room's ambient environment.
    static func gradientImage(top: SIMD3<Float>, bottom: SIMD3<Float>) -> CGImage? {
        let size = CGSize(width: 64, height: 32)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [Daylight.color(top).cgColor, Daylight.color(bottom).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }.cgImage
    }

    // MARK: - Showcase

    /// Played before Mochi's trip.
    var roomShowcase: [ShowcaseStep] { [] }

    /// Each animation once, then her walk and jumps there and back.
    func playAll() {
        guard let walker, !isShowcasing else { return }
        let b = walker.behavior
        var steps: [ShowcaseStep] = [
            .init(label: "Purr", seconds: 2.6) { [unowned self] in purr() },
            .init(label: "Ear twitch", seconds: 1.4) { b.perform(.twitch) },
            .init(label: "Listening", seconds: 2.8) { b.perform(.listen) },
            .init(label: "Slow blink", seconds: 2.4) { b.perform(.slowBlink) },
            .init(label: "Yawn", seconds: 3.2) { b.perform(.yawn) },
            .init(label: "Tail flick", seconds: 1.6) { b.perform(.flick) },
            .init(label: "Tail curl", seconds: 3.4) { b.perform(.curl) },
            .init(label: "Washing", seconds: 5.4) { b.perform(.groom) },
            .init(label: "Falling asleep", seconds: 7) { b.perform(.doze(7)) },
        ]
        steps += roomShowcase
        if walker.canTrip {
            steps.append(.init(label: "Stretch, walk and jump", seconds: nil) { walker.trip(stretch: true) })
            steps.append(.init(label: "And back", seconds: nil) { walker.trip() })
        }
        wandered = walker.wandering
        walker.wandering = false
        showcase = steps
        showcaseTime = 0
        steps[0].start()
        onShowcase?(steps[0].label)
    }

    private func advanceShowcase(_ dt: Float) {
        guard let step = showcase.first, let walker else { return }
        showcaseTime += dt
        let done = step.seconds.map { showcaseTime >= $0 } ?? (showcaseTime > 0.3 && !walker.moving)
        guard done else { return }
        step.end()
        showcase.removeFirst()
        showcaseTime = 0
        if let next = showcase.first {
            next.start()
            onShowcase?(next.label)
        } else {
            walker.wandering = wandered
            onShowcase?(nil)
        }
    }
}

/// RealityKit draws a frame only when something in the scene changed, and a still room (the Board, a sleeping cat)
/// changes nothing. A room's view that grew back from the point it shrinks to under a cover would show its last,
/// one-point frame, an empty backdrop, until something moved. For `seconds` after `open` the room writes its pivot
/// every frame, which makes every entity under it count as moved, whatever the drawable's size settles to meanwhile.
struct RedrawWindow {
    static let seconds: Float = 0.5
    private var until: Float = -.infinity

    mutating func open(at time: Float) { until = time + Self.seconds }

    /// Whether a frame at `time` writes the pivot: when its turn changed, or while the window is open.
    func writes(at time: Float, changed: Bool) -> Bool { changed || time <= until }
}
