import DecorInterface
import FeatureGames
import GamesInterface
import Pet
import RoomInterface
import SwiftUI
import Design

/// The only view the shell has of the room. It takes a value and a controller used for its identity, and so
/// re-evaluates only when the input changes (`.equatable()`); the room's own state is read by the stage inside,
/// where a tick can't reach the shell.
struct RoomHost: View, Equatable {
    let input: RoomInput
    let controller: RoomController

    static func == (a: Self, b: Self) -> Bool { a.input == b.input && a.controller === b.controller }

    var body: some View {
        let _ = controller.probe.hostBody()
        ZStack {
            RoomStage(input: input, controller: controller)
            // Over the room, under everything the shell draws over the room. Not on another tab: its page is drawn
            // on the backdrop alone, and the room's picture would show through it.
            if input.visibility != .hidden {
                RoomCover(controller: controller)
            }
        }
        .onChange(of: PartnerSight(input), initial: true) { _, sight in
            controller.partnerSeen(here: sight.here, visible: sight.visible)
        }
    }
}

/// The part of the input the Bedroom's lamps read.
private struct LampsInput: Equatable {
    let choice: Bool?
    let fades: Bool

    init(_ input: RoomInput) {
        choice = input.lights
        fades = input.lightsFade
    }
}

/// The part of the input the cat's notice of the partner reads.
private struct PartnerSight: Equatable {
    let here: Bool
    let visible: Bool

    init(_ input: RoomInput) {
        here = input.partnerHere
        visible = input.visibility == .visible
    }
}

/// Whether the room's view is a point while no room can be seen. Its size changes only while the app is in front:
/// a view that shrank as the app left the front and grew as it returned drew nothing after a game had been played,
/// with the game open or closed, though its frames ran and its room was attached. It renders nothing in the
/// background, so it keeps the size it had.
enum RoomViewSize {
    static func isShrunk(wanted: Bool, inFront: Bool, phase: ScenePhase) -> Bool {
        phase == .active ? wanted : inFront
    }
}

/// The City's window is a SwiftUI layer under the Bedroom's RealityKit view, seen through the hole in its wall. It is
/// drawn only while that view is: a covered room is transparent, and the window alone would float over the backdrop.
enum RoomWindowLayer {
    static func isShown(scene: RoomScene, visibility: RoomVisibility) -> Bool {
        scene == .city && visibility == .visible
    }
}

/// What is drawn for one input: the City's window under the room and the room itself while it can be seen.
private struct RoomStage: View {
    let input: RoomInput
    let controller: RoomController

    @Environment(\.scenePhase) private var scenePhase
    @State private var shrunkInFront = false
    private var visible: Bool { input.visibility == .visible }
    private var wantsShrunk: Bool { !visible && controller.loop == nil }

    var body: some View {
        let _ = controller.probe.stageBody()
        ZStack {
            // The City window's view, seen through the hole in the room's wall; never takes a touch.
            if !controller.isStandIn, RoomWindowLayer.isShown(scene: input.scene, visibility: input.visibility),
                let window = controller.cityWindowView
            {
                CityWindowLayer(view: window)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .ignoresSafeArea()
            }

            if controller.isStandIn {
                // A stand-in for the room under the UI tests, which cannot draw RealityKit on CI's virtual Macs.
                Color.clear
                    .contentShape(.rect)
                    .allowsHitTesting(input.visibility == .visible && controller.game == nil)
                    .modifier(RoomTapCounter())
                    .ignoresSafeArea()
            } else if let scene = controller.scene(for: input.scene) {
                // One view for the app's life. A RealityView that goes away takes the GPU side of what it drew with
                // it a few seconds later, so a room moved into a new one after that draws nothing until relaunch.
                // While no room can be seen it holds an empty one, paused and transparent. A RealityView renders every
                // frame while it exists, so it also shrinks to one point: each of those frames is next to nothing.
                // On its own renderer the view is never freed and its frames stop while it is not shown, so it stays
                // full size and keeps its room.
                let loop = controller.loop
                let shrunk = RoomViewSize.isShrunk(wanted: wantsShrunk, inFront: shrunkInFront, phase: scenePhase)
                DioramaView(scene: visible || loop != nil ? scene : controller.offStage,
                            paused: !visible || controller.corner != nil, petPulse: controller.petPulse,
                            showsBubble: !input.decor.isArranging, rendering: input.rendering, loop: loop,
                            onPet: { controller.petted() }, onTouch: { controller.fingerMoved($0) })
                .background(RoomPixelsProbe(pixels: controller.pixels))
                .simultaneousGesture(SpatialTapGesture().onEnded { controller.roomTapped(at: $0.location) })
                .frame(width: shrunk ? 1 : nil, height: shrunk ? 1 : nil)
                .onGeometryChange(for: Bool.self, of: { $0.size.width > 1 }) { controller.coverSized($0) }
                .allowsHitTesting(visible && controller.game == nil)
                // With no picture to stand in, the room fades in on the backdrop once it has drawn.
                .opacity(visible && !controller.hidesRoom ? 1 : 0)
                .animation(Motion.fade(RoomCoverTiming.fade), value: controller.hidesRoom)
                .accessibilityHidden(true)
                .modifier(RoomTapCounter())
                .ignoresSafeArea()

                if visible, controller.game == nil { CatVoice(name: input.catName, pronouns: input.catPronouns, controller: controller) }
            }

            if visible, controller.game == nil, case .at(let piece, _, _, let spoken) = input.play {
                PlayVoice(piece: piece, spoken: spoken, layout: input.decor.layout, controller: controller)
            }
        }
        .onChange(of: wantsShrunk, initial: true) { _, wanted in
            if scenePhase == .active { shrunkInFront = wanted }
        }
        .onChange(of: scenePhase) { _, phase in
            SceneTrace.event("phase", "\(phase)")
            if phase == .active { shrunkInFront = wantsShrunk }
            if phase == .background { controller.coverWentAway() }
        }
        // The room's view no longer drives a room it doesn't show; the next look starts it again.
        .onChange(of: visible) { _, visible in
            SceneTrace.event("room visible", "\(visible) \(input.visibility)")
            if visible {
                controller.coverShown(input.scene)
            } else {
                controller.coverLeft()
                controller.stop()
            }
            controller.looked()
        }
        .onAppear { if visible { controller.coverShown(input.scene) } }
        // Another room in this one's place: the one leaving stands in until the new one has drawn.
        .onChange(of: input.scene) { _, scene in
            guard visible else { return }
            controller.coverLeft()
            controller.coverShown(scene)
        }
        // A game in its own corner holds the room still and empty under it; coming back, the room draws again.
        .onChange(of: controller.corner != nil) { _, cornered in
            if cornered {
                controller.coverLeft()
            } else if visible {
                controller.coverShown(input.scene)
            }
        }
        .onChange(of: input.rendering, initial: true) { _, rendering in controller.setRendering(rendering) }
        .onChange(of: LampsInput(input), initial: true) { _, lamps in controller.setLights(lamps.choice, fades: lamps.fades) }
        .onChange(of: input.decor, initial: true) { _, decor in controller.showDecor(decor) }
        .onChange(of: input.play, initial: true) { _, play in controller.showPlay(play) }
        .onChange(of: input.mouse, initial: true) { _, mouse in controller.showMouse(mouse) }
        .onChange(of: input.motes, initial: true) { _, motes in controller.showMotes(motes) }
        .onChange(of: input.rendering.splatRate, initial: true) { _, rate in SplatSkinner.limit(toHertz: rate) }
        .onChange(of: input.sway, initial: true) { _, sway in controller.setSway(sway) }
        .onChange(of: input.coat) { controller.coatChanged() }
        // Her status is read once a second only while she can be seen; under a cover or a sheet that hides her it
        // waits, and the first look back reads it at once.
        .task(id: input.visibility == .visible && controller.hasHome) {
            guard input.visibility == .visible, controller.hasHome else { return }
            await controller.watchStatus()
        }
    }
}

/// The room as VoiceOver meets it: one element named for her, saying what she does, that pets her on a double tap.
/// Its own view, so her status changing re-evaluates only this and never the stage.
private struct CatVoice: View {
    let name: String
    let pronouns: CatPronouns
    let controller: RoomController

    var body: some View {
        Color.clear
            .contentShape(.rect)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue(controller.status.spoken)
            .accessibilityHint(pronouns.say(.doubleTapToPet))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { controller.petted() }
            .accessibilityAction(named: "Treat or play") { controller.careAsked() }
            .accessibilityIdentifier("cat")
    }
}

/// The piece the games live at, as VoiceOver meets it: a button over the piece that says what waits there and
/// opens the games. Where the room can't say where the piece is on screen yet, it covers the room.
private struct PlayVoice: View {
    let piece: String
    let spoken: String
    let layout: DecorLayout
    let controller: RoomController

    /// The room has drawn its first frames by then, so a tap's test can find the piece.
    private static let settle = Duration.seconds(1)

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var size = CGSize.zero
    @State private var frame: CGRect?

    private struct Look: Equatable {
        let size: CGSize
        let layout: DecorLayout
        let piece: String
        let voiceOver: Bool
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .overlay(alignment: .topLeading) {
                Color.clear
                    .contentShape(.rect)
                    .frame(width: frame?.width ?? size.width, height: frame?.height ?? size.height)
                    .offset(x: frame?.minX ?? 0, y: frame?.minY ?? 0)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("Play together")
                    .accessibilityValue(spoken)
                    .accessibilityHint("Opens your games for two")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { controller.playPressed() }
                    .accessibilityIdentifier("playPlace")
            }
            .ignoresSafeArea()
            .task(id: Look(size: size, layout: layout, piece: piece, voiceOver: voiceOver)) {
                guard voiceOver else { return }
                try? await Task.sleep(for: Self.settle)
                guard !Task.isCancelled else { return }
                frame = controller.playFrame(in: size)
            }
    }
}

/// The mini-game over the room, while one is played: its own scene in the corner, or the room itself for the laser.
/// The shell puts it over its own chrome, which a game hides.
struct RoomGameLayer: View {
    let controller: RoomController
    @Environment(\.haptics) private var haptics

    var body: some View {
        ZStack {
            CornerStage(controller: controller)
            game
        }
    }

    @ViewBuilder private var game: some View {
        if let game = controller.game, let room = controller.gameRoom {
            if controller.playsInCorner {
                if let corner = controller.corner {
                    let emit = controller.emit
                    GameView(session: GameSession(game: game, room: corner, catLife: controller.catLife, haptics: haptics,
                                                  kitchen: controller.kitchenOrder,
                                                  tell: { emit.yield(.kitchen($0)) },
                                                  listen: { [weak controller] in controller?.listenToKitchen($0) })) {
                        controller.endGame()
                    }
                    .id(game)
                    .transition(.opacity)
                }
            } else {
                GameView(session: GameSession(game: game, room: room, catLife: controller.catLife, haptics: haptics)) {
                    controller.endGame()
                }
                .id(game)
                .transition(.opacity)
            }
        }
    }
}
