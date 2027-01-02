import BilletKit
import DrawInterface
import FeatureOnboarding
import FeatureShop
import Persistence
import FeatureStory
import StoryInterface
import FeatureUs
import DecorInterface
import FeatureDecor
import FeatureGames
import FeatureInbox
import FeatureMischief
import FeatureSchool
import MomentsInterface
import ServerSync
import WidgetInterface
import WidgetUI
import ProfileInterface
import RoomInterface
import SwiftUI
import Design
import TipKit
import Transport
import UsInterface
import WidgetBridge
import WidgetKit
import WidgetOffersInterface
import FeatureWidgetOffers
import KitchenInterface
import Wire

struct HomeView: View {
    /// Owned by OurioApp: a `@State` default here would read every store again on each pass of the app's `body`.
    @Binding var state: HomeState
    @State var room = RoomController()
    /// The splash stays over everything until the room has loaded (see `lift()`).
    @State var launching = true
    /// The tab bar's top edge, global, which a purchase's card keeps clear of.
    @State private var tabBarTop: CGFloat?
    /// The top of the pet and Decorate row over the tab bar, global, while it shows; the card keeps clear of it too.
    @State private var petControlsTop: CGFloat?
    /// The finger on the tab bar, and the bar's capsule in `space`, where `TabScrubLayer` takes its touches.
    @State private var tabTouch = Store<TabBarMachine>(initial: .idle) { _ in nil }
    @State private var tabCapsule = CGRect.zero
    /// The splash is still drawn while it fades out after `launching` ends, though it takes no touches by then.
    @State private var splashDrawn = true
    /// The room has drawn whole once (`RoomEvent.drew`): launch is over.
    @State private var roomDrew = false
    /// A room switch is under way; another waits for it.
    @State private var switchingRoom = false
    /// Nil without a server to buy packs through.
    @State private var coinPacks: CoinPacksModel?
    @State private var coinsShown: CoinsAsk?
    @State private var petSheetShown = false
    /// Nil without a server: then Plus has no row anywhere.
    @State private var plus: PlusModel?
    @State private var claim: ClaimModel?
    @State private var showsClaim = false
    /// The claim sheet opens by itself once, on the first open that finds a link on the clipboard.
    @AppStorage("webClaimOffered") private var claimOffered = false
    @State private var showsPlus = false
    /// Where the Plus sheet was opened from, as `PaywallShown` reports it.
    @State private var plusPlacement: PlusPlacement = .home
    /// The one card about Plus, on screen at most once on this phone.
    /// The Plus card on screen, once per moment.
    @State private var plusInviteShown: PlusInvite?
    /// At most one Plus card per launch, so a dismissed one is never followed by the next moment's.
    @State private var plusInvitedThisLaunch = false
    /// Read once from `plusWelcomeStore`: the card hasn't been on screen yet.
    @State private var plusWelcome: PlusWelcome?
    @AppStorage(OnboardingFlow.doneKey) private var onboarded = false
    /// What the partner did while this phone was away, shown a few seconds after coming back.
    @State private var homecoming: HomecomingLine?
    /// The notifications card, offered after the partner did something for this phone's person.
    @State private var pushPrimer = DrawingSync.pushPrimer(memory: Self.pushPrimerMemory)
    private static let pushPrimerMemory = DrawingSync.pushPrimerMemory()
    /// One offer per open of the app: the widget offers and the notification primer share it.
    @State private var offerSlot = HomeOfferSlot()
    @Environment(WidgetOfferStore.self) private var widgetOffers: WidgetOfferStore?
    /// The header and the tab bar as a perf run wants them drawn; glass, as shipped, otherwise.
    @State private var hud = HUDArm.launch
    @State private var sheetGround = SheetGroundStyle.opaque
    /// Labs → Performance: suspects switched off while the app runs, and its frame meter.
    @State private var perfLab = PerfLab(defaults: .standard)
    @State private var tabClock = TabSwitchClock()
    @State private var partner = PartnerFollow()
    @State private var partnerWait = PartnerWait()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Hints.self) var hints
    @Environment(ServerSession.self) var session: ServerSession?
    @AppStorage(AppSettings.brainCardKey) private var brainCard = false
    /// The Bedroom's lamps on this phone, a `BedroomLights.Choice`.
    @AppStorage(BedroomLights.storageKey) private var bedroomLights = BedroomLights.Choice.unset.rawValue
    /// The time the light switch was last checked against: it shows from the evening to the morning.
    @State private var lightsClock = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppSettings.quietRoomKey) private var quietChrome = QuietChrome.off
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var quiet = QuietRoom.store()
    @AppStorage(AppSettings.gamesInRoomKey) private var gamesInRoomSwitch = PlayPlace.startsOn
    @State private var playPlace = PlayPlace.store()
    @State private var playOpening: PlayOpening?
    var hasRoomChoice: Bool { state.rooms.variant.hasRoomChoice }
    /// Shown once, after onboarding: a swipe down counts as seen too.
    private var pairEndedNotice: Binding<PairEnded?> {
        Binding(
            get: { onboarded ? session?.pairEndNotice : nil },
            set: { if $0 == nil { session?.pairEndedSeen() } })
    }
    @State private var height: CGFloat = 0
    /// Where the header ends on screen, for the room's cover to cut its picture at.
    @State private var headerBottom: CGFloat = 0
    /// The rooms already counted as opened since the app came to the front, so each is reported once.
    @State var reportedRooms: Set<RoomKind> = []

    private var showsBoard: Bool { state.tab == .moments && state.momentsMode == .board }
    private var showsRoom: Bool { state.tab == .world || showsBoard }
    private var roomScene: RoomScene { showsBoard ? .board : state.room.scene }
    /// Something hides the room whole, or near enough: the canvas, the Inbox, the composer, the profile with its
    /// Settings, the Coins sheet, her sheet (full height with her name and pronouns), or the app not in front. The
    /// sheets that open at their content's height (an item, the mood) leave the room showing, and live.
    private var roomCovered: Bool {
        state.drawing || state.showsInbox || state.composingNote != nil || state.showsProfile || coinsShown != nil
            || petSheetShown || scenePhase != .active
    }
    private var roomOnScreen: Bool { showsRoom && !roomCovered }
    /// The World's room can be seen; when it can't, its last frame is kept to show on the way back.
    private var worldOnScreen: Bool { state.tab == .world && !roomCovered }
    /// The World's chrome may step back while she is only watched.
    private var quietAllowed: Bool {
        quietChrome != .off && !QuietRoom.scripted && !voiceOver && !launching && worldOnScreen && room.game == nil
    }

    /// In three parts: as one modifier chain, `body` takes the Release type-checker past its time limit on Xcode 26.
    var body: some View {
        playing(presenting(following(layout)))
    }

    /// The Living room's piece the games live at, while Labs or the server has them there. Every way into a Plus
    /// game reads the same gate, so a new game past the free one meets the locked page wherever it starts.
    private func playing(_ content: some View) -> some View {
        content
        .modifier(PlayPresenting(state: state, store: playPlace, opening: $playOpening))
        .modifier(PlayNewsFeed(state: state, store: playPlace, on: gamesInRoom))
        .modifier(KitchenPresenting(state: state, room: room, session: session))
        .onChange(of: playShown, initial: true) { _, shown in playPlace.send(.shown(shown)) }
        .environment(\.playGate, PlayGate(access: session?.playAccess.state ?? .unknown))
        .environment(\.kitchenGate, session?.playAccess.state.kitchenGate ?? KitchenGate())
        .task(id: (gamesInRoom || state.kitchenOn) && session?.isPaired == true) {
            guard gamesInRoom || state.kitchenOn else { return }
            session?.playAccess.send(.ask)
        }
    }

    private var gamesInRoom: Bool { PlayPlace.isOn(gamesInRoomSwitch, remote: state.rooms.remote) }

    /// The place the games live at: the piece while it stands in the Living room, nothing while it is stored.
    private var roomPlay: RoomPlay {
        let piece = PlayPlaceMachine.piece
        guard gamesInRoom, roomScene == .home, state.decor.state.layout.placement(of: piece) != nil else { return .none }
        let place = playPlace.state
        return .at(piece: piece, light: place.light, steady: reduceMotion, spoken: place.waiting ?? "Nothing new")
    }

    /// The Living room is on screen with its place, and nothing over it: a first look can happen.
    private var playShown: Bool {
        guard case .at = roomPlay else { return false }
        return roomInput.visibility == .visible && !arranging && room.game == nil && playOpening == nil
    }

    private func openPlay() {
        guard gamesInRoom, playOpening == nil else { return }
        let fresh = Set(playPlace.state.context.unseen.map(\.key))
        session?.playAccess.send(.ask)
        playPlace.send(.opened)
        guard case .open(_, let explains) = playPlace.state else { return }
        playOpening = PlayOpening(fresh: fresh, explains: explains)
    }

    private func following(_ content: some View) -> some View {
        content
        .modifier(StreakNudging(streak: state.streak))
        .task {
            LaunchSignposts.event("home first frame")
            FrameTimings.installIfAsked()
            OurioPerf.start(state: state, hud: { hud = $0 }, sheetGround: { sheetGround = $0 }, selectRoom: select)
            await lift()
        }
        .onChange(of: state.shop.owned, initial: true) { _, owned in state.decor.send(.owned(owned)) }
        .onChange(of: plus?.hasPlus == true, initial: true) { _, hasPlus in
            state.decor.send(.plus(hasPlus))
        }
        // The wall's rows follow what the server last said, so they don't change once Plus loads.
        .onChange(of: wallHasPlus, initial: true) { _, hasPlus in
            state.moments.wallSlots = MomentWall.slots(hasPlus: hasPlus)
        }
        .onChange(of: state.room, initial: true) { _, kind in
            state.decor.send(.roomChanged(kind == .city ? .bedroom : .living))
        }
        .onChange(of: state.shop.serverLayout, initial: true) { _, layout in
            state.decorSync.client = { [weak session] in session?.shopSync }
            state.decorSync.heard(layout, stowed: state.shop.serverStowed)
        }
        .onChange(of: state.shop.serverStowed) { _, stowed in
            state.decorSync.heard(state.shop.serverLayout, stowed: stowed)
        }
        .task {
            if let item = UserDefaults.standard.string(forKey: "decorate") { state.decor.send(.opened(item: item == "closet" ? nil : item)) }
            state.mischief.cue = { [room] in room.mischief($0) }
            state.schoolLink.stage.perform = { [room] in room.school($0) }
            // After the launch: see `roomBuildDelay`.
            try? await Task.sleep(for: Self.roomBuildDelay)
            guard !Task.isCancelled else { return }
            room.load()
            for await event in room.events { handle(event) }
        }
        // Nil until the room exists, so the photos are printed once it does and again only when the pins or the wall
        // size change.
        .task(id: wallPins) {
            guard let wallPins else { return }
            let images = await state.moments.filmPrints(for: wallPins.pins, maxPixels: MomentStore.wallPixels)
            if !Task.isCancelled { room.setPolaroids(images, slots: wallPins.slots) }
        }
        .task(id: boardKey + [room.hasBoard ? "board" : ""]) {
            guard room.hasBoard else { return }
            let pins = await BoardFaces.pins(state: state, paired: session?.isPaired == true)
            if !Task.isCancelled { room.setPins(pins) }
        }
        .onChange(of: showsBoard) {
            // DioramaView swaps the root by itself; the room that was showing stops so two never drive at once.
            room.show(roomScene)
        }
        // Settings › Labs asks for the showcase, once it is closed.
        .onChange(of: [state.notes.notes.count, state.moments.moments.count]) {
            withAnimation(Motion.spring(0.4)) { state.openAwaited() }
        }
        .onChange(of: state.showcaseRequested) { _, requested in
            guard requested else { return }
            state.showcaseRequested = false
            room.playAll()
        }
        .onChange(of: state.room) {
            room.clearShowcase()
            reportOpened(state.room)
        }
        // A variant with one room never leaves Home on a room it lacks.
        .onChange(of: state.rooms.variant) { _, variant in
            if !variant.kinds.contains(state.room) { select(variant.kinds[0]) }
        }
        .onChange(of: state.tab) { _, tab in
            tabClock.began(tab.title)
            OurioPerf.tabShown(tab)
            if tab == .world { room.perfShown(state.room) }
            if tab != .world, hasRoomChoice { prepareRooms() }
        }
        // Pets from the widget and the control reach Mochi when the app comes back.
        .onChange(of: state.care.petPulse) {
            room.purr()
            hints.done(PetHint())
        }
        .onChange(of: state.care.treatsGiven) { hints.done(TreatHint()) }
        .onChange(of: session?.inbox.unread ?? 0) { old, new in if new > old { partnerActed(.sent) } }
        .onChange(of: state.decor.state.isArranging) { _, arranging in if arranging { state.events(.decoratingOpened) } }
        .onChange(of: state.tab, initial: true) { visitHints() }
        .task { hints.isHeldOut = { [rooms = state.rooms] in rooms.remote.variant(of: Experiments.hints) == HintHoldout.hold } }
        .onChange(of: scenePhase, initial: true) { old, phase in phaseChanged(from: old, to: phase) }
        .task { await followLightsClock() }
        .onChange(of: quietAllowed, initial: true) { _, allowed in quiet.send(.allowed(allowed)) }
    }

    private func presenting(_ content: some View) -> some View {
        content
        #if DEBUG
        .modifier(DemoSheets())
        #endif
        .sheet(isPresented: caseOpen) {
            CaseSheet(
                store: state.story, cat: state.petName, partner: state.partnerWords,
                portrait: state.thumbnail("Hero-\(state.coatName)", 512))
        }
        .task(id: storyKey) { followStory() }
        .sheet(isPresented: schoolOpen) {
            SchoolSheet(
                store: state.school, cat: state.petName, partner: state.partnerWords,
                viewer: state.profile.couple.pair?.users[state.profile.couple.viewer])
        }
        .task(id: schoolKey) { followSchool() }
        .sheet(item: $state.composingNote) { mode in
            NoteComposer(state: state, mode: mode)
        }
        .sheet(isPresented: $state.showsInbox) {
            if let inbox = session?.inbox {
                InboxSheet(model: inbox, state: state) { target in
                    withAnimation(Motion.spring(0.4)) { state.open(target) }
                    guard state.awaitsTarget else { return }
                    Task {
                        await textSync?.receive()
                        await photoSync?.receive()
                    }
                }
            } else {
                InboxSignedOut(petName: state.petName, isPaired: state.profile.couple.pair != nil)
            }
        }
        .onChange(of: state.shop.coinsAsk) { _, ask in
            guard let ask else { return coinsShown = nil }
            Task {
                // A short buy comes from a sheet that closes first: the Coins sheet waits for it to go.
                if ask.missing > 0 { try? await Task.sleep(for: .milliseconds(450)) }
                coinsShown = ask
            }
        }
        .sheet(item: $coinsShown, onDismiss: { state.shop.coinsAsk = nil }) { ask in
            CoinsSheet(state: state, packs: coinPacks, ask: ask)
        }
        .sheet(item: $state.openedShopItem) { item in
            ItemSheet(item: item, state: state)
        }
        .fullScreenCover(isPresented: $state.drawing) {
            LockCanvasView(
                state: state, api: session?.api,
                model: DrawModel(room: session?.liveRoom(), partner: state.partnerWords),
                reach: canvasReach,
                coinPacks: coinPacks)
        }
        .task { await DrawingSync.watchLiveActivities() }
        .task { loadCoinPacks() }
        .task(id: session?.isPaired) {
            loadPlus()
            plus?.reload()
            await plus?.follow()
        }
        .task(id: [session?.isSignedIn == true, scenePhase == .active]) { await offerClaim() }
        .onChange(of: claim?.state.isOffered == true) { _, offered in
            guard offered else { return }
            Task { await openClaimOnce() }
        }
        .onChange(of: claim?.state.isClaimed == true) { _, claimed in
            if claimed { plus?.reload() }
        }
        .sheet(isPresented: $showsClaim) {
            if let claim { ClaimSheet(model: claim) }
        }
        .environment(claim)
        .task { plusWelcome = Self.plusWelcomeStore.load() }
        .onChange(of: plusInviteDue) { _, due in
            guard let due, var shown = plusWelcome else { return }
            shown.markShown(due, at: .now)
            Self.plusWelcomeStore.save(shown)
            plusWelcome = shown
            plusInvitedThisLaunch = true
            withAnimation(Motion.fade(0.3)) { plusInviteShown = due }
        }
        .onChange(of: state.tab) { _, tab in
            if tab != .world { plusInviteShown = nil }
        }
        .modifier(PartnerWaiting(
            wait: partnerWait, session: session, events: state.events, waits: waitsForPartner, clear: catAskClear,
            carePulse: state.care.petPulse, cat: state.petName, partner: state.partnerWords.subject))
        .modifier(WhatsNewPresenting(
            homeShown: !launching && onboarded,
            portrait: { [state] in state.thumbnail("Hero-\(state.coatName)", 512) }))
        .modifier(WidgetOffersPresenting(
            store: widgetOffers, homeShown: !launching && onboarded && state.tab == .world,
            paired: session?.isPaired == true || WidgetOffersPresenting.isDemo,
            notes: state.notes, viewer: state.viewer, partner: state.partnerWords, slot: $offerSlot,
            otherCard: plusInviteShown != nil))
        .sheet(isPresented: $showsPlus) {
            if let plus {
                PlusSheet(
                    model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
                    placement: plusPlacement)
            }
        }
        .environment(plus)
        .task(id: session?.isPaired) { await followPair() }
        .onChange(of: session?.isPaired, initial: true) { old, paired in
            partnerSync?.send(paired == true ? .paired : .unpaired)
            // The session moved notes and moments to Past pairs as the pair began or ended: read what's left
            // before anything sends the unsent ones.
            if let old, old != paired {
                state.refresh(reloading: true)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        .sheet(item: pairEndedNotice) { notice in
            PairEndedSheet(notice: notice, kept: session?.kept) { invite in
                session?.pairEndedSeen()
                if invite { state.showsProfile = true }
            }
        }
        .modifier(ResendsUnsent(
            paired: session?.isPaired == true, photos: state.moments.unsent.map(\.id), notes: state.notes.unsent.map(\.id),
            sendPhotos: { await photoSync?.sendUnsent() ?? false },
            sendNotes: { await textSync?.sendUnsent() ?? false },
            sendCatEvents: { await room.flushCat() }))
        .onReceive(NotificationCenter.default.publisher(for: .pushTokenChanged)) { _ in
            Task { await session?.registerPushTokens() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .coupleChanged)) { _ in state.profile.reload() }
        .onOpenURL { url in
            guard let link = DeepLink(url: url) else { return }
            withAnimation(Motion.spring(0.4)) { state.open(link) }
        }
        .environment(\.sheetGround, sheetGround)
        .environment(perfLab)
        .onAppear { perfLab.quality.quiet = { [room] in room.quiet() } }
        #if DEBUG || LABS_YES
        .onAppear { perfLab.statsSource = { [room] tier in room.roomStats(tier: tier) } }
        .onChange(of: perfLab.state, initial: true) { _, state in room.setPerf(state) }
        #endif
    }

    private var layout: some View {
        ZStack {
            // The bokeh drifts only around a room: under the Shop, Moments and Us it holds still, so their scrolling
            // and the glass over them never redraw a moving backdrop every frame. It holds still through a game too:
            // redrawn under a game's stage it starved the stage's frames, and the kitchen froze after its first food.
            WarmBackdrop(drifts: roomOnScreen && room.game == nil && perfLab.isOn(.drift) && perfLab.tier.plan.sway)

            // The City window's view, seen through the hole in the room's wall; never takes a touch.
            RoomHost(input: roomInput, controller: room).equatable()

            Group {
                switch state.tab {
                case .shop:
                    ShopView(state: state)
                case .moments:
                    MomentsView(state: state)
                case .us:
                    UsView(state: state)
                case .world:
                    // The room switch is in the header's bar, so it shares the header's glass container.
                    Color.clear
                }
            }
            .perfLab(perfLab)
            // Tab to tab, the new page is all there in its first frame and swaps in at once, as the system's tab bar
            // does. A fade either way shows a page half drawn, and an old frame fading over the new one also sits
            // under the glass of the bars, which then show the old chrome through them.
            .transition(.identity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // The same header, in the same place, on every tab, and the tab bar: bars over the tab, so its scroll
            // view runs full-bleed under both and only its content is inset.
            .bars(fades: !showsRoom, softEdges: perfLab.isOn(.scrollEdges)) {
                if hud != .hidden {
                    AppHeader(state: state, invite: waitsForPartner ? partnerWait : nil, erase: {
                        room.stop()
                        HomeState.eraseAll()
                        state = HomeState(stores: .live(events: state.events, directory: AppGroup.container))
                        Task { await followPair() }
                    }) {
                        if state.tab == .world {
                            // The room switch, and at the row's other end what acts on the room: its lights, Decorate
                            // and the cat with her needs. Her daily line about the partner hangs from her portrait.
                            VStack(spacing: Space.s) {
                                HStack(spacing: GlassMetrics.gap) {
                                    // First claim on the row: its places stay in view while they fit beside the controls.
                                    RoomSwitch(state: state, select: select).layoutPriority(1)
                                    Spacer(minLength: 0)
                                    if room.game == nil, !arranging { roomControls }
                                }
                                if waitsForPartner, partnerWait.isAsking, room.game == nil, !arranging {
                                    CatAskBubble(
                                        wait: partnerWait, cat: state.petName, partner: state.partnerWords.subject)
                                    .transition(.opacity)
                                }
                                if let homecoming, room.game == nil, !arranging {
                                    HomecomingLabel(line: homecoming)
                                        .transition(
                                            .opacity.combined(with: .scale(Self.homecomingGrowth, anchor: .topTrailing)))
                                        .task(id: homecoming) { await letHomecomingGo() }
                                }
                            }
                            .transition(.opacity)
                        } else if state.tab == .moments {
                            MomentsSwitch(state: state).transition(.opacity)
                        } else if state.tab == .shop {
                            ShopChips(state: state).transition(.opacity)
                        }
                    }
                    .padding(.horizontal, TabMetrics.side)
                    .padding(.top, Space.xs)
                    .environment(\.glassRendering, barGlass)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { headerBottom = $0 }
                }
            } bottom: {
                // The bar's place only. A page's scroll view takes its bars into itself, so a bar set here is built
                // anew with every page, and a pill on its way to the new tab would start again where it ends.
                if hud != .hidden { BarPlace(height: TabBar.height, softens: !showsRoom) }
            }
            .modifier(QuietFade(store: quiet, chrome: quietChrome))
            .opacity(room.game == nil ? 1 : 0)

            // One bar for every tab, over the place the pages keep clear for it.
            if hud != .hidden {
                TabBar(state: state, touch: tabTouch, capsule: $tabCapsule)
                    .opacity(arranging ? 0 : 1)
                    .allowsHitTesting(!arranging)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { tabBarTop = $0 }
                    .padding(.horizontal, TabMetrics.side)
                    .environment(\.glassRendering, barGlass)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .modifier(QuietFade(store: quiet, chrome: quietChrome))
                    .opacity(room.game == nil ? 1 : 0)
            }

            // Over the chrome: while a game is played nothing else of Home shows.
            RoomGameLayer(controller: room)

            // The composer and the canvas play it over themselves while they're up.
            if state.composingNote == nil, !state.drawing {
                PurchaseMoment(state: state, floor: toastFloor)
            }
        }
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        // The tab bar's touches, over it and outside its glass, so a switch under the bar never cuts a slide short.
        .overlay(alignment: .topLeading) {
            if hud != .hidden, room.game == nil, !arranging {
                TabScrubLayer(state: state, touch: tabTouch, capsule: tabCapsule)
                    .modifier(QuietFade(store: quiet, chrome: quietChrome))
            }
        }
        // Above the tab bar, so both stay clear of the "+" in the right corner. Whole in the World's first frame, like
        // the page: the World's last frame shows them over the room until it draws, so a fade in from nothing would
        // blink them out between the two.
        .overlay(alignment: .bottom) {
            ZStack {
                if state.tab == .world, room.game == nil, !arranging { petControls }
            }
            .modifier(QuietFade(store: quiet, chrome: quietChrome))
        }
        .overlay {
            if arranging, room.game == nil, state.tab == .world { DecorTouchLayer(controller: room) }
        }
        .overlay(alignment: .bottom) {
            if arranging, room.game == nil {
                DecorPanel(state: state) { state.decor.send(.closed) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.spring(0.3), value: arranging)
        .overlay {
            if hud != .hidden, room.game == nil, !arranging { HintLayer(hints: hints) }
        }
        .background { TouchWatcher { [quiet] in quiet.send(.touched) } }
        #if DEBUG || LABS_YES
        .overlay(alignment: .topTrailing) {
            if perfLab.state.meter {
                PerfLabMeter(lab: perfLab, room: roomInput.visibility, tabs: tabClock.times)
                    .padding(.trailing, Space.l)
                    .padding(.top, Space.xl * 2)
            }
        }
        #endif
        .overlay(alignment: .topLeading) {
            if brainCard && state.tab == .world {
                RoomBrainCard(controller: room)
                .padding(.leading, Space.l)
                .padding(.top, 120)
            }
        }
        // Covered by the splash, Home is not there for VoiceOver or UI tests either: a tap aimed at a control under
        // the splash would land on the splash.
        .accessibilityHidden(launching && splashDrawn)
        // Over the room rather than in place of it: RealityKit keeps drawing underneath, so the room is already
        // warmed up and whole when the splash lifts. It takes every touch until then: a drag let through would turn
        // a room no one can see yet.
        .overlay {
            // Faded by state, not by a removal transition: a view on its way out keeps its last state, so it would
            // still take touches and still be in the accessibility tree through the fade.
            if splashDrawn {
                LaunchSplash()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Ourio is opening")
                    .accessibilityIdentifier("launch-splash")
                    .opacity(launching ? 1 : 0)
                    .scaleEffect(launching ? 1 : 1.08)
                    .allowsHitTesting(launching)
                    .accessibilityHidden(!launching)
            }
        }
    }

    @ViewBuilder private var roomControls: some View {
        if BedroomLights.showsSwitch(in: state.room.scene, at: lightsClock) { lightsButton }
        let waiting = state.decor.state.closetCount
        GlassIconButton(symbol: "sofa.fill", label: "Decorate", badge: waiting > 0 ? .count(waiting) : .none) {
            state.decor.send(.opened(item: nil))
        }
        .accessibilityIdentifier("decorate")
        petButton
    }

    private var petButton: some View {
        PetButton(state: state, needs: { room }) { game in
            state.care.played(game)
            room.play(game)
        } onSheet: { shown in
            petSheetShown = shown
        }
    }

    /// Long enough to read the line twice; it goes back into the header after.
    private static let homecomingShown: Duration = .seconds(6)
    /// The line grows out of the row above it from this share of its size, from the cat's corner.
    private static let homecomingGrowth: CGFloat = 0.9

    private func letHomecomingGo() async {
        guard (try? await Task.sleep(for: Self.homecomingShown)) != nil else { return }
        withAnimation(Motion.spring()) { homecoming = nil }
    }

    private var petControls: some View {
        let hunting = state.mischiefOn && state.mischief.isHunting
        return VStack(alignment: .leading, spacing: Space.m) {
            if hunting {
                HuntStrip(state: state, room: state.room.mischief) { select(RoomKind($0)) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // Nothing offers itself over a hunt: the offers wait, unseen, until the strip is gone.
            if !hunting { offerCards }
            if let showcase = room.showcase { ShowcaseLabel(label: showcase) }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { petControlsTop = $0 }
        .onDisappear { petControlsTop = nil }
        .padding(.horizontal, TabMetrics.side)
        .padding(.bottom, TabBar.height + GlassMetrics.gap)
        .transition(.opacity)
    }

    @ViewBuilder private var offerCards: some View {
        if let offer = pushPrimer.state.offer {
            PushPrimerCard(offer: offer, cat: state.petName, avatar: state.coatAvatarName) {
                pushPrimer.send(.turnOnTapped)
            } notNow: {
                withAnimation(Motion.fade(0.3)) { pushPrimer.send(.notNowTapped) }
            }
            .transition(.opacity)
        }
        if let offer = widgetOffers?.state.card {
            widgetOfferCard(offer)
                .transition(.opacity)
        }
        if let plusInviteShown {
            PlusWelcomeCard(invite: plusInviteShown) {
                self.plusInviteShown = nil
                plusPlacement = .home
                showsPlus = true
            } dismiss: {
                withAnimation(Motion.fade(0.3)) { self.plusInviteShown = nil }
            }
            .transition(.opacity)
        }
    }

    /// Where a drawing lands for the partner, for the canvas; nil without one. A Debug launch with
    /// `-drawReachDemo yes`, `no` or `unknown` says it without a server.
    private var canvasReach: DrawingReach? {
        #if DEBUG
        if let demo = UserDefaults.standard.string(forKey: "drawReachDemo") {
            return DrawingReach(partnerHasDrawingWidget: demo == "unknown" ? nil : demo == "yes")
        }
        #endif
        guard session?.isPaired == true else { return nil }
        return DrawingReach(partnerHasDrawingWidget: session?.partnerHasDrawingWidget)
    }

    private func widgetOfferCard(_ shown: WidgetOfferShown) -> some View {
        let content = PartnerNewsOnPhone.content(notes: state.notes, viewer: state.viewer)
        return WidgetOfferCard(copy: WidgetOfferCopy(shown, partner: state.partnerWords)) {
            widgetOffers?.send(.howToOpened)
        } dismiss: {
            withAnimation(Motion.fade(0.3)) { widgetOffers?.send(.dismissed) }
        } art: {
            WidgetOfferArt(shown: shown, content: content, avatar: state.coatAvatarName)
        }
    }

    /// Made on first use for the session in the environment, and again for a new one; nil without a server.
    private var partnerSync: PartnerSync? {
        guard let session else { return nil }
        return partner.sync(for: session) {
            let sync = Self.partnerSync(session: session, state: state, room: room)
            sync.send(session.isPaired ? .paired : .unpaired)
            if scenePhase == .active { sync.send(.cameToFront) }
            return sync
        }
    }

    /// Its own method: inline in `body`, the closure tips the type-checker over its time limit.
    private func phaseChanged(from old: ScenePhase, to phase: ScenePhase) {
        switch phase {
        case .active:
            lightsClock = .now
            // The first call is launch, where every store has just been read.
            state.refresh(reloading: old != phase)
            for _ in 0..<state.takeWidgetFeeds() { room.feed() }
            room.appOpened()
            state.sendPronouns = { room.pronounsChosen() }
            state.sendName = { room.nameChosen() }
            visitHints()
            Task {
                await DrawingSync.requestPushes(asking: false)
                await session?.registerPushTokens()
                await session?.catNudges.resend()
                if let kinds = await WidgetFamilyWatch.kindsOnScreen() {
                    await session?.syncDrawingWidgetToken(placed: kinds.contains(.drawing))
                }
            }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "uitestPushPrimer") {
                let partner = state.partnerWords.sentenceStart
                partnerActed(.cared(deed: "\(partner) fed \(CatProfile.name())"))
            }
            #endif
            // The pair's cat and streak catch up, and what this phone did offline goes. Their own task, so a slow
            // download above doesn't hold them up.
            Task {
                await room.syncCat()
                state.refreshPronouns()
                await state.streak.refresh()
            }
            partnerSync?.send(.cameToFront)
            refreshRooms()
            if !launching {
                reportOpened(state.room)
                // A pack paid while the server was out of reach; at launch `Transaction.updates` sends it already.
                if let payments = session?.payments { Task { await payments.settleUnfinished() } }
            }
        case .background:
            state.didEnterBackground()
            pushPrimer.send(.backgrounded)
            partnerSync?.send(.wentAway)
            reportedRooms = []
            widgetOffers?.send(.backgrounded)
            offerSlot.free()
        default: break
        }
    }

    /// Building the room and RealityKit's first frames of it hold the main thread for seconds on a slow phone. Inside
    /// the launch, that time counts toward the system's launch watchdog, which kills the app (App Review reports it as
    /// a crash on launch). Waiting lets the backdrop's first frame end the launch.
    private static let roomBuildDelay: Duration = .seconds(1)

    /// Its own method: inline in `body`, the closure tips the Release type-checker over its time limit on Xcode 26.
    private static let plusWelcomeStore = PlusWelcomeStore.storage(
        (try? AppGroupStorage.appGroup(identifier: AppGroupStorage.billetIdentifier))
            ?? .directory(URL.applicationSupportDirectory.appending(path: "Plus")),
        now: { .now })

    /// What the server last said of the pair's Plus, for the rows and the wall before it answers again.
    private static let plusLastKnown = LastKnown<PlusGlance>.stored(in: .standard, key: "plus.lastKnown")

    /// Its own property for the Release type-checker, like `plusWelcomeStore`.
    private var wallHasPlus: Bool {
        if let plus { return plus.hasPlusLastKnown }
        return Self.plusLastKnown.load()?.hasPlus ?? false
    }

    private func loadPlus() {
        guard plus == nil, let session else { return }
        let shop = state.shop
        plus = PlusModel(
            payments: session.payments, client: session.plus, labs: Self.isLabsBuild, events: state.events,
            lastKnown: Self.plusLastKnown
        ) {
            shop.received($0)
        }
    }

    /// Asks the server, each time the app comes to the front signed in, whether a claim code is taken.
    private func offerClaim() async {
        guard session?.isSignedIn == true, scenePhase == .active, let session else { return }
        if claim == nil {
            claim = ClaimModel(client: session.webClaim)
        }
        claim?.send(.appeared)
    }

    /// Only after onboarding, and only when a link waits on the clipboard: the success page copies the claim
    /// link before the App Store. Asking whether there is one shows no paste prompt.
    private func openClaimOnce() async {
        guard !claimOffered, onboarded, claim?.state.isOffered == true else { return }
        guard await Self.clipboardHasLink() else { return }
        claimOffered = true
        showsClaim = true
    }

    /// Off the main actor: the pasteboard answers on a queue of its own, where a main-actor closure would trap.
    nonisolated private static func clipboardHasLink() async -> Bool {
        await withCheckedContinuation { done in
            UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { @Sendable result in
                done.resume(returning: (try? result.get())?.contains(.probableWebURL) ?? false)
            }
        }
    }

    #if DEBUG || LABS_YES
        private static let isLabsBuild = true
    #else
        private static let isLabsBuild = false
    #endif

    /// After onboarding, the pair's first streak or their first gift, on the World, with the pair together and
    /// nothing from the partner waiting.
    private var plusInviteDue: PlusInvite? {
        guard let plus, let plusWelcome, !plusInvitedThisLaunch, !launching, state.tab == .world,
            homecoming == nil
        else { return nil }
        return plusWelcome.invite(
            onboarded: onboarded, paired: session?.isPaired == true,
            partnerWaiting: (session?.inbox.unread ?? 0) > 0, entry: plus.entry,
            streaked: state.streak.streak.best >= Self.firstStreakDays, gifted: state.shop.hasGifted)
    }

    /// The first streak the app celebrates.
    private static let firstStreakDays = LoveStreak.milestones[0]

    /// The splash's own intro: the cat, the glow and the name landing (`LaunchSplash`).
    private static let splashIntro = Duration.seconds(1.6)
    /// A splash never stays longer than the room's own cover waits, room drawn or not: lifted sooner, it would open
    /// on a room still held invisible.
    private static let splashLongest = RoomCoverMachine.longestWait

    private func loadCoinPacks() {
        guard coinPacks == nil, let payments = session?.payments else { return }
        let shop = state.shop
        coinPacks = CoinPacksModel(payments: payments) {
            await shop.refresh()
            await shop.loadHistory()
        }
    }

    /// Ends the launch once the room has drawn whole: never sooner than the splash's own little intro, never later
    /// than `splashLongest`. The splash then fades and grows a touch as the room under it is revealed.
    private func lift() async {
        try? await Task.sleep(for: Self.splashIntro)
        await ScreenFrames.until(timeout: Self.splashLongest - Self.splashIntro) { roomDrew }
        LaunchSignposts.event("room ready")
        withAnimation(Motion.fade(0.8)) { launching = false } completion: {
            splashDrawn = false
            visitHints()
        }
        LaunchSignposts.event("splash lifting")
        // `-room city` on launch opens the City room, for recordings and screenshots.
        if UserDefaults.standard.string(forKey: "room") == "city" || state.rooms.variant.firstRoom == .city {
            select(.city)
        } else if room.hasHome {
            room.perfShown(.home)
        }
        #if DEBUG
        // `-tab shop` (or moments, us) opens that tab, for screenshots.
        if let name = UserDefaults.standard.string(forKey: "tab"),
           let tab = HomeTab.allCases.first(where: { $0.title.lowercased() == name }) {
            state.tab = tab
        }
        // `-openLink us/calendar` (any deep link's path) opens it as the link would, for screenshots without the
        // system's "Open in Ourio?" that a link from outside raises.
        if let path = UserDefaults.standard.string(forKey: "openLink"),
           let url = URL(string: "ourio://\(path)"), let link = DeepLink(url: url) {
            try? await Task.sleep(for: .seconds(2))
            state.open(link)
        }
        #endif
        reportOpened(state.room)
        await ShopView.prewarm(state.shop.offers)
    }

    /// Visits another room with one crossfade: the room's cover stands in with the room as it was, and fades out once
    /// the new room has drawn. The City is built under the cover, which hides the moment it holds the main thread.
    private func select(_ kind: RoomKind) {
        guard kind != state.room, !switchingRoom else { return }
        if kind == .city { hints.done(RoomsHint()) }
        SceneTrace.event("room switch began", "\(kind)")
        switchingRoom = true
        // Set without an animation, so the chrome that reads the room changes in place and only the room's cover
        // fades; the room under the cover follows it.
        state.room = kind
        Task {
            // One pass for the cover to be on screen before the room under it changes.
            try? await Task.sleep(for: .milliseconds(60))
            // The Board may have come on screen since the tap; the room driven is the one drawn now.
            self.room.show(roomScene)
            self.room.perfShown(kind)
            switchingRoom = false
        }
    }

    /// The other rooms are built under a tab, once its page has faded in and holds still, so the first switch to
    /// one doesn't build it in front of the cat.
    private func prepareRooms() {
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard state.tab != .world else { return }
            for kind in state.rooms.variant.kinds { room.prepare(kind.scene) }
        }
    }

    /// The shell's coordinate space, for what lies over the bars from outside them.
    static let space = "home"

    /// The highest of what stands along the bottom, which a purchase's card sits above: the pet and Decorate row
    /// on the World, the tab bar elsewhere, nothing while the bars are hidden.
    private var toastFloor: CGFloat? {
        guard hud != .hidden else { return nil }
        let controls = state.tab == .world && room.game == nil && !arranging ? petControlsTop : nil
        return [tabBarTop, controls].compactMap { $0 }.min()
    }

    private var lightsChoice: BedroomLights.Choice { BedroomLights.Choice(rawValue: bedroomLights) ?? .unset }

    private var lightsButton: some View {
        let lit = BedroomLights.isLit(lightsChoice)
        return GlassIconButton(
            symbol: lit ? "lightbulb.fill" : "lightbulb", label: lit ? "Turn the lights off" : "Turn the lights on"
        ) {
            bedroomLights = BedroomLights.toggled(lightsChoice).rawValue
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("roomLights")
    }

    /// Wakes at six, morning and evening, so the light switch comes and goes on time.
    private func followLightsClock() async {
        while !Task.isCancelled {
            let next = BedroomLights.nextChange(after: .now)
            guard (try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 1)))) != nil else { return }
            lightsClock = .now
        }
    }

    /// The header's and the tab bar's glass: a perf run's arm, flat while Labs → Performance has it off.
    private var barGlass: GlassRendering { perfLab.isOn(.barGlass) ? hud.glass : .flat }

    private var roomInput: RoomInput {
        let plan = perfLab.tier.plan
        let visibility: RoomVisibility =
            roomOnScreen && !plan.still ? .visible : (showsRoom ? .covered : .hidden)
        let rate = perfLab.isOn(.splatRate) ? 30 : 0
        return RoomInput(
            scene: roomScene, coat: CatCoat.current(), visibility: visibility,
            catName: state.petName, catPronouns: state.pronouns, partnerHere: session?.partnerHere == true,
            motes: perfLab.isOn(.motes) && plan.motes,
            sway: perfLab.isOn(.sway) && plan.sway, decor: roomDecor,
            rendering: RoomRendering(
                antialiasing: perfLab.isOn(.msaa) && plan.antialiasing, hdr: perfLab.isOn(.hdr) && plan.hdr,
                splatRate: [rate, plan.splatRate].filter { $0 > 0 }.min() ?? 0,
                activeRate: plan.activeRate, idleRate: plan.idleRate, scale: plan.scale, bloom: plan.bloom,
                sunShadow: plan.sunShadow, widestLightOnly: plan.widestLightOnly, ambientLift: plan.ambientLift,
                pulseSlowdown: plan.pulseSlowdown),
            lights: BedroomLights.lamps(lightsChoice, at: lightsClock), lightsFade: !reduceMotion, play: roomPlay,
            mouse: state.mischiefOn ? state.mischief.drawn : nil, headerBottom: headerBottom)
    }

    /// The two accounts of the pair while it has the mysteries; empty otherwise.
    private var storyKey: [String] {
        let couple = state.profile.couple
        guard session?.isPaired == true, state.rooms.isOn(.story),
              let users = couple.pair?.users, let mine = users[couple.viewer], let theirs = users[couple.other] else { return [] }
        return [mine, theirs]
    }

    private func followStory() {
        state.storyLink.client = session.map { .live($0.api) } ?? .offline
        state.story.send(.disabled)
        guard let mine = storyKey.first, let theirs = storyKey.last, let casebook = EpisodeCatalog.casebook else { return }
        state.story.send(.enabled(casebook, Side(viewer: mine, partner: theirs)))
    }

    /// Whether this pair has the school, and whose session reaches it.
    private var schoolKey: [String] {
        guard session?.isPaired == true, state.schoolOn, let users = state.profile.couple.pair?.users else { return [] }
        return users.values.sorted()
    }

    private func followSchool() {
        state.schoolLink.client = session.map { .live($0.api) } ?? .offline
        state.school.send(.disabled)
        guard !schoolKey.isEmpty else { return }
        state.school.send(.enabled)
    }

    private var schoolOpen: Binding<Bool> {
        Binding { state.school.state.isOpen } set: { if !$0 { state.school.send(.dismissed) } }
    }

    private var caseOpen: Binding<Bool> {
        Binding { state.story.state.isOpen } set: { if !$0 { state.story.send(.dismissed) } }
    }

    private var arranging: Bool { state.decor.state.isArranging }

    /// Signed in, past onboarding and with no partner: the cat waits for them on Home.
    private var waitsForPartner: Bool {
        guard onboarded, let session else { return false }
        return !session.isPaired && session.signIn.state == .signedIn
    }

    /// Nothing over the World but the room and its controls, so the cat's line has the screen to itself.
    private var catAskClear: Bool {
        let sheet = state.composingNote != nil || state.drawing || state.showsProfile || state.showsInbox
            || state.openedShopItem != nil
        let card = plusInviteShown != nil || widgetOffers?.state.card != nil || pushPrimer.state.offer != nil
        return state.tab == .world && !launching && hud != .hidden && room.game == nil && !arranging && !sheet
            && hints.staged.isEmpty && !card && room.showcase == nil
    }

    private var roomDecor: RoomDecor {
        let arranging = state.decor.state
        let mode: RoomDecor.Mode =
            arranging.isArranging ? .arranging(selected: arranging.selection, fits: arranging.isValid, ghost: arranging.origin) : .showing
        return RoomDecor(layout: arranging.layout, mode: mode)
    }

    private func handle(_ event: RoomEvent) {
        switch event {
        case .decor(let gesture): handleDecor(gesture)
        case .catPetted: withAnimation(Motion.spring(0.4)) { state.care.pet() }
        case .pinOpened(let id):
            if CasePin.owns(id) { state.story.send(.opened) } else { state.openedPin = PinRoute(id: id) }
        case .drawAsked: state.composingNote = .draw
        case .careAsked: state.showsPetSheet = true
        case .spotsKnown(let map): state.mischief.roomSpots(map)
        case .playOpened: openPlay()
        case .drew: roomDrew = true
        case .kitchen(.plusAsked):
            plusPlacement = .kitchen
            showsPlus = true
        case .kitchen(let event): state.kitchen.handle(event)
        case .partnerCared(let care):
            let partner = state.partnerWords.sentenceStart
            withAnimation(Motion.spring(0.3)) {
                homecoming = HomecomingLine(care, partner: partner, cat: CatProfile.name())
            }
            if let deed = HomecomingLine.mostTellingDeed(care, partner: partner, cat: CatProfile.name()) {
                partnerActed(.cared(deed: deed))
            }
        }
    }

    /// Paired with a server only: without one there are no notifications to offer. A Debug build's
    /// `-uitestPushPrimer YES` offers it at launch as if the partner had just fed the cat, since a Simulator build
    /// without signing cannot pair.
    private func partnerActed(_ reason: PushPrimerMachine.Reason) {
        var paired = session?.isPaired == true
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "uitestPushPrimer") { paired = true }
        #endif
        guard paired, pushPrimer.state == .watching else { return }
        let words = state.partnerWords
        let offer = PushPrimerMachine.Offer(partner: words.subject, partnerAtStart: words.sentenceStart, reason: reason)
        Task {
            let moment = PushPrimerMachine.Moment(
                permission: await DrawingSync.pushPermission(), lastOffered: Self.pushPrimerMemory.lastOffered(),
                now: .now)
            withAnimation(Motion.spring(0.3)) {
                pushPrimer.partnerActed(offer, moment, mayOffer: { offerSlot.claim(.notifications) })
            }
        }
    }

    private func handleDecor(_ gesture: DecorGesture) {
        switch gesture {
        case .tapped(let id): state.decor.send(.roomTapped(id))
        case .tappedEmpty: state.decor.send(.emptyTapped)
        case .dragBegan(let id): state.decor.send(.dragBegan(id))
        case .dragged(let placement): state.decor.send(.dragged(placement))
        case .dropped: state.decor.send(.dropped)
        case .cancelled: state.decor.send(.dragCancelled)
        }
    }

    private var wallPins: WallPins? {
        guard room.hasHome else { return nil }
        let pins = state.moments.pinned
        return WallPins(pins: pins, slots: MomentWall.shown(pinned: pins.count, slots: state.moments.wallSlots))
    }
}

/// What the room's garland shows: the pinned photos and how many places it hangs.
private struct WallPins: Equatable {
    let pins: [Moment]
    let slots: Int
}

private struct ShowcaseLabel: View {
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
            Text(label)
                .contentTransition(.opacity)
        }
        .ourioScaledFont(size: 14, weight: .semibold, design: .rounded, relativeTo: .subheadline)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .foregroundStyle(Ink.glassGlyph)
        .padding(.horizontal, 14)
        .padding(.vertical, Space.s)
        .frame(minHeight: 40)
        .glass(.capsule, role: .bar)
        .frame(minHeight: Size.control)
        .accessibilityLabel("Playing \(label)")
    }
}

/// Holds a session's `PartnerSync` across passes of `HomeView`. Another session gets its own; the one before stops
/// following.
@MainActor
final class PartnerFollow {
    private var current: (session: ObjectIdentifier, sync: PartnerSync)?

    func sync(for session: ServerSession, make: () -> PartnerSync) -> PartnerSync {
        let id = ObjectIdentifier(session)
        if let current, current.session == id { return current.sync }
        current?.sync.send(.wentAway)
        let sync = make()
        current = (id, sync)
        return sync
    }
}
