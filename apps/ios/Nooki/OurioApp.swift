import FeatureOnboarding
import FeatureUs
import MomentsInterface
import Persistence
import ServerSync
import WidgetInterface
import WidgetUI
import ProfileInterface
import Transport
import StoreKit
import SwiftUI
import Design
import UsInterface
import WhatsNewInterface
import WidgetOffersInterface
import Wire

@main
struct OurioApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    /// Nil when the build has no server; the app then keeps everything on the phone.
    @State private var session: ServerSession?
    @State private var onboarding: OnboardingFlow
    @State private var hints: Hints
    @State private var home: HomeState
    /// Nil in a build without a server, which has no account to report to.
    @State private var events: EventQueue?
    /// Nil in a build without a server.
    @State private var installs: InstallReporter?
    /// Nil in a bundle without a version, and in a launch that skips onboarding by argument.
    @State private var whatsNew: WhatsNewStore?
    @State private var widgetOffers: WidgetOfferStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var sessions = SessionMeter()

    init() {
        if !Self.isHostingTests { CrashReports.start() }
        LaunchSignposts.event("app init")
        #if LABS_YES
        // Metal reads it when it first draws; Labs > Performance switches it, and it starts off.
        if PerfLabMachine.State.saved(in: .standard).isOn(.metalHud) { setenv("MTL_HUD_ENABLED", "1", 1) }
        #endif
        NavigationBarStyle.prepare()
        // Date card pictures are immutable files the cards fetch through the shared session; room for all of them.
        URLCache.shared = URLCache(memoryCapacity: 16 << 20, diskCapacity: 64 << 20)
        let parts = LaunchSignposts.interval("assemble") { Self.assemble() }
        _session = State(initialValue: parts.session)
        _hints = State(initialValue: parts.hints)
        _onboarding = State(initialValue: parts.onboarding)
        _home = State(initialValue: parts.home)
        _events = State(initialValue: parts.events)
        _installs = State(initialValue: parts.installs)
        _whatsNew = State(initialValue: parts.whatsNew)
        _widgetOffers = State(initialValue: parts.widgetOffers)
    }

    /// Everything a launch builds from what is on the phone; building it again after the account is deleted is a
    /// first launch.
    private struct Parts {
        let session: ServerSession?
        let hints: Hints
        let onboarding: OnboardingFlow
        let home: HomeState
        let events: EventQueue?
        let installs: InstallReporter?
        let whatsNew: WhatsNewStore?
        let widgetOffers: WidgetOfferStore
    }

    nonisolated private static let eventsFile = "analytics-events.json"

    private static func eventQueue(_ api: APIClient) -> EventQueue {
        EventQueue(
            saved: SharedFile.read([ClientEvent].self, from: eventsFile, decoder: AppModules.eventDecoder()) ?? [],
            send: api.reportEvents,
            save: { SharedFile.write($0, to: eventsFile) })
    }

    nonisolated private static let installKey = "installReport"

    /// A launch before onboarding is done is the install's first, unless an older build already ran.
    private static func installReporter(_ api: APIClient, firstLaunch: Bool) -> InstallReporter {
        let defaults = UserDefaults.standard
        let saved = defaults.data(forKey: installKey).flatMap {
            try? JSONDecoder().decode(InstallReporter.Record.self, from: $0)
        }
        return InstallReporter(
            saved: saved, firstLaunch: firstLaunch, send: api.reportInstall,
            storefront: { await Storefront.current?.countryCode },
            save: { defaults.set(try? JSONEncoder().encode($0), forKey: installKey) })
    }

    private static func assemble() -> Parts {
        let session: ServerSession? = Self.isHostingTests ? nil : Backend.live().map {
            ServerSession(backend: $0, pastPairs: PastPairs(directory: AppGroup.container))
        }
        let client: OnboardingClient = session?.onboarding ?? .offline
        let api: APIClient = session?.api ?? .offline
        let canInvite = session.map { !$0.isPaired } ?? false
        Hints.configure()
        CatProfile.moveToAppGroup()
        StreakNudge.moveToAppGroup()
        let hints = Hints(report: api.reportEvents)
        let onboarding = OnboardingFlow(
            client: client, report: api.reportEvents, queue: AnswerQueue(), defaults: .standard, catNames: CatProfile.store, canInvite: canInvite,
            hasServer: session != nil, asksTogetherSince: true,
            togetherSinceChosen: { day in
                let profile = CoupleStore(directory: AppGroup.container)
                profile.update(names: profile.couple.names ?? [:], togetherSince: day)
                NotificationCenter.default.post(name: .coupleChanged, object: nil)
            },
            requestPushes: { await DrawingSync.requestPushes(asking: true) },
            nameChosen: { name in
                let profile = CoupleStore(directory: AppGroup.container)
                var names = profile.couple.names ?? [:]
                names[profile.couple.viewer] = name
                profile.update(names: names, togetherSince: profile.couple.togetherSince)
                NotificationCenter.default.post(name: .coupleChanged, object: nil)
            },
            coatChanged: { CatRoom.forgetMochi() })
        let events = session.map { eventQueue($0.api) }
        let installs = session.map { installReporter($0.api, firstLaunch: !onboarding.isFinished) }
        // Read before onboarding can finish in this launch: a fresh install never gets the sheet.
        let whatsNew = AppVersion.bundle.flatMap { version in
            onboardingSkippedByArgument
                ? nil : WhatsNewStore.whatsNew(current: version, onboarded: onboarding.isFinished, memory: .preferences)
        }
        let stores = LaunchSignposts.interval("stores") { HomeStores.live(events: events?.reporter ?? .none, directory: AppGroup.container) }
        let reporter = events?.reporter ?? .none
        let widgetOffers = WidgetOfferStore.widgetOffers(memory: .preferences) { reporter($0) }
        return Parts(
            session: session, hints: hints, onboarding: onboarding, home: HomeState(stores: stores), events: events,
            installs: installs, whatsNew: whatsNew, widgetOffers: widgetOffers)
    }

    private func startOver() {
        events?.forget()
        let parts = Self.assemble()
        session = parts.session
        hints = parts.hints
        onboarding = parts.onboarding
        home = parts.home
        events = parts.events
        installs = parts.installs
        whatsNew = parts.whatsNew
        widgetOffers = parts.widgetOffers
    }

    var body: some Scene {
        WindowGroup {
            if Self.isHostingTests {
                // The unit tests run on the main actor; the room would keep it busy drawing the whole time.
                Color.black
            } else {
                HomeView(state: $home)
                    // A new coat loads Mochi again, so the room is built anew around her.
                    .id(onboarding.wornCoat)
                    .preferredColorScheme(.dark)
                    .environment(session)
                    .environment(\.usServer, usServer)
                    .environment(hints)
                    .environment(\.startOver, StartOver { startOver() })
                    .environment(\.eventReporter, events?.reporter ?? .none)
                    .environment(\.haptics, .setting)
                    .environment(whatsNew)
                    .environment(widgetOffers)
                    .overlay {
                        if !onboarding.isFinished {
                            OnboardingView(
                                flow: onboarding, pairing: session?.pairing, scenery: AppOnboardingScenery(), signedIn: session?.isSignedIn ?? false,
                                inviteBase: session?.baseURL, alreadyPaired: session?.isPaired ?? false,
                                paired: { session?.pairingFinished() },
                                demoPartner: demoPartnerPairing, retrySignIn: session.map { $0.signIn.retry },
                                signInFailure: signInFailure)
                                // Drawn over Home, which hides itself from VoiceOver only while its splash shows;
                                // a modal view is the only one VoiceOver reads.
                                .accessibilityAddTraits(.isModal)
                                .transition(.opacity)
                        }
                    }
                    .animation(Motion.fade(0.4), value: onboarding.isFinished)
                    .onOpenURL { url in
                        let inviteCode: String? = if case .invite(let code) = DeepLink(url: url) { code } else { nil }
                        installs?.opened(url, invite: inviteCode != nil)
                        guard let inviteCode else { return }
                        events?.record(ClientEvent(.inviteLinkOpened, detail: "app"))
                        onboarding.join(code: inviteCode)
                    }
                    // Silent: the account key in the iCloud Keychain is the account, so there is nothing to ask.
                    .task(id: session.map(ObjectIdentifier.init)) {
                        session?.signIn.appeared()
                        await session?.refreshDateCatalog()
                        await session?.refreshGuessCatalog()
                    }
                    .task(id: session?.isSignedIn) { await session?.checkDemoPartner() }
                    .task(id: installs.map(ObjectIdentifier.init)) { await installs?.run() }
                    // The saved record may be older than the pair: the partner can join while this app is closed or
                    // on another screen.
                    .task(id: PairWatch(session: session, active: scenePhase == .active)) {
                        guard scenePhase == .active else { return }
                        await session?.watchPair()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .roomCatCoatTaken)) { _ in
                        onboarding.coatTaken()
                    }
                    .onChange(of: onboarding.isFinished, initial: true) { hints.onboardingFinished(onboarding.isFinished) }
                    // Sent as the app comes to the front and as it leaves, besides a few seconds after each event.
                    .onChange(of: scenePhase, initial: true) { _, phase in
                        guard let events else { return }
                        for event in sessions.moved(to: SessionMeter.Phase(phase), at: .now) { events.record(event) }
                        guard phase != .inactive else { return }
                        Task {
                            if phase == .active {
                                await WidgetFamilyWatch.check(report: events.reporter)
                                await PushReceipts.drain(report: events.reporter)
                            }
                            await events.flush()
                        }
                    }
            }
        }
    }

    private var usServer: (any UsServer)? {
        #if DEBUG
        if let demo = LandingDemo.server { return demo }
        #endif
        return session
    }

    private var signInFailure: SignInFailure? {
        guard case .failed(let failure, _)? = session?.signIn.state else { return nil }
        return failure
    }

    /// Built on its own: written inline, the compiler cannot check `body`.
    private var demoPartnerPairing: (() -> Void)? {
        // Dev server only, and only in builds that are not the App Store's.
        guard session?.demoPartner == false, Self.isPreReleaseBuild else { return nil }
        return { pairWithDemoPartner() }
    }

    private func pairWithDemoPartner() {
        Task { try? await session?.pairWithDemoPartner() }
    }

    private static var isPreReleaseBuild: Bool {
        #if DEBUG
        true
        #else
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    /// UI tests, screenshots and perf runs skip onboarding with `-onboardingDone YES`. Such a launch is no update from
    /// 1.0: it neither shows What's new over Home nor saves a version, unless a Debug build's `-uitestWhatsNew YES`
    /// asks for the sheet.
    private static var onboardingSkippedByArgument: Bool {
        let defaults = UserDefaults.standard
        #if DEBUG
        if defaults.bool(forKey: "uitestWhatsNew") { return false }
        #endif
        return defaults.volatileDomain(forName: UserDefaults.argumentDomain)[OnboardingFlow.doneKey] != nil
    }

    private static let isHostingTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}

/// What restarts the pair watch: another launch's session, a sign-in, a pairing, an invite shown or ended, or the
/// app coming to the front.
private struct PairWatch: Equatable {
    let session: ObjectIdentifier?
    let signedIn: Bool
    let paired: Bool
    let inviting: Bool
    let active: Bool

    @MainActor init(session: ServerSession?, active: Bool) {
        self.session = session.map(ObjectIdentifier.init)
        signedIn = session?.isSignedIn ?? false
        paired = session?.isPaired ?? false
        inviting = session?.pairing.isWaiting ?? false
        self.active = active
    }
}

extension SessionMeter.Phase {
    fileprivate init(_ phase: ScenePhase) {
        switch phase {
        case .active: self = .front
        case .inactive: self = .aside
        case .background: self = .away
        @unknown default: self = .aside
        }
    }
}
