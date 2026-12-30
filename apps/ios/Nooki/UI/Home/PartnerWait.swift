import BilletKit
import Design
import FeatureOnboarding
import FeaturePairing
import Foundation
import Observation
import SwiftUI
import Transport
import UserNotifications
import Wire

/// Home while the account has no partner: the cat's wait for them, the one-tap invite and the cat asking once a day
/// (docs/onboarding.md). Runs `CatAskMachine` and `InviteSendMachine`; what they ask of the phone is done here.
@MainActor
@Observable
final class PartnerWait {
    static let memoryKey = "catAsk.memory"

    @ObservationIgnored private let defaults: UserDefaults
    /// The account's reporter, set once Home has one.
    @ObservationIgnored var events = EventReporter.none
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var ask: Store<CatAskMachine>!
    @ObservationIgnored private var send: Store<InviteSendMachine>!
    /// Read through on each use: the session replaces its pairing once one finishes or the account changes.
    @ObservationIgnored weak var session: ServerSession?
    /// Whether Home is clear for the cat's line, as of the last look.
    @ObservationIgnored var screenClear = false
    private var askState = CatAskMachine.State.off
    private var sendState = InviteSendMachine.State.idle
    /// The pairing sheet, opened from the invite's long press or when a code could not be made.
    private(set) var showsPairing = false

    init(defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = { .now }) {
        self.defaults = defaults
        self.now = now
        ask = Store(initial: .off, changed: { [weak self] in self?.askState = $0 }) { [weak self] output in
            await self?.run(output)
            return nil
        }
        send = Store(initial: .idle, changed: { [weak self] in self?.sendState = $0 }) { [weak self] output in
            await self?.run(output)
            return nil
        }
    }

    var isAsking: Bool {
        if case .asking = askState { true } else { false }
    }

    var isDue: Bool {
        if case .due = askState { true } else { false }
    }

    var isGettingCode: Bool { sendState == .gettingCode }

    func pairingShown(_ shown: Bool) {
        if showsPairing != shown { showsPairing = shown }
    }

    var today: Int { CatAsk.day(of: now()) }

    func waiting(_ waits: Bool) {
        guard waits else {
            ask.send(.stoppedWaiting)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [InviteReminder.id])
            return
        }
        ask.send(.waiting(memory()))
    }

    func opened() { ask.send(.moment(CatAskMoment(.opened, day: today, inviteOut: inviteOut))) }

    func cared() { ask.send(.moment(CatAskMoment(.cared, day: today, inviteOut: inviteOut))) }

    func screen(clear: Bool) { ask.send(.screen(clear: clear, day: today)) }

    func askAccepted() { ask.send(.inviteTapped) }

    func askDeclined() { ask.send(.notNowTapped) }

    func inviteTapped() { send.send(.tapped(status)) }

    func pairingChanged() { send.send(.pairingChanged(status)) }

    /// Replaces the pending reminder with the next one, when notifications are already allowed; never asks for them.
    func planReminder(cat: String, partner: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [InviteReminder.id])
        guard let since = waitingSince, let fire = InviteReminder.next(since: since, now: now()) else { return }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        case .denied, .notDetermined: return
        @unknown default: return
        }
        let content = UNMutableNotificationContent()
        content.title = InviteReminder.title(cat: cat)
        content.body = InviteReminder.body(partner: partner)
        content.sound = .default
        content.threadIdentifier = InviteReminder.thread
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: InviteReminder.id, content: content, trigger: trigger))
    }

    private var waitingSince: Int? {
        switch askState {
        case .off: nil
        case .quiet(let memory), .due(let memory), .asking(let memory): memory.since
        }
    }

    private var status: InviteStatus {
        guard let pairing = session?.pairing else { return .none(failed: true) }
        return InviteStatus(pairing.state, now: Int(now().timeIntervalSince1970 * 1000))
    }

    /// An invite is out and has not run out.
    var inviteOut: Bool {
        if case .out = status { true } else { false }
    }

    private func memory() -> CatAskMemory {
        if let data = defaults.data(forKey: Self.memoryKey),
           let kept = try? JSONDecoder().decode(CatAskMemory.self, from: data) {
            return kept
        }
        let fresh = CatAskMemory(since: today)
        keep(fresh)
        return fresh
    }

    private func keep(_ memory: CatAskMemory) {
        guard let data = try? JSONEncoder().encode(memory) else { return }
        defaults.set(data, forKey: Self.memoryKey)
    }

    private func run(_ output: CatAskMachine.Output) {
        switch output {
        case .keep(let memory): keep(memory)
        case .report(.shown): events(.tipShown, detail: CatAsk.hintId)
        case .report(.action): events(.tipAction, detail: CatAsk.hintId)
        case .report(.dismissed): events(.tipDismissed, detail: CatAsk.hintId)
        case .invite: inviteTapped()
        }
    }

    private func run(_ output: InviteSendMachine.Output) {
        switch output {
        case .createInvite: session?.pairing.createInvite()
        case .share(let code):
            guard let server = session?.baseURL else { return }
            let events = events
            InviteShareSheet.present(PairingCopy.invite(code: code, server: server)) { channel in
                events(.inviteShared, detail: channel.rawValue)
            }
        case .openPairing: pairingShown(true)
        }
    }
}

/// The partner's place in the header while the account has none: an empty avatar with a plus that sends the invite,
/// a paper plane once one is out. A long press offers the other way in, the partner's code.
struct PartnerInviteSlot: View {
    let wait: PartnerWait
    /// `PartnerWords.subject`: "Ilya", "your partner".
    let partner: String
    /// `PartnerWords.possessive`: "Ilya's", "your partner's".
    let possessive: String

    @Environment(\.haptics) private var haptics

    var body: some View {
        Button {
            haptics.play(.confirm)
            wait.inviteTapped()
        } label: {
            ZStack {
                if wait.isGettingCode {
                    ProgressView()
                        .tint(Ink.glassGlyph)
                } else {
                    Image(systemName: wait.inviteOut ? "paperplane.fill" : "plus")
                        .font(.ourioHeadline)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .foregroundStyle(Ink.glassGlyph)
            .frame(width: Size.control, height: Size.control)
            // The glass sits behind the glyph and takes no touch itself: over the RealityKit room a glass view on the
            // control swallows the tap.
            .background { Color.clear.glass(.circle, role: .control).allowsHitTesting(false) }
            .contentShape(.circle)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(wait.isGettingCode)
        .contextMenu {
            Button("Enter \(possessive) code", systemImage: "keyboard") { wait.pairingShown(true) }
        }
        .accessibilityLabel(wait.inviteOut ? "Send the invite again" : "Invite \(partner)")
        .accessibilityHint("Sends a link with your code")
        .accessibilityIdentifier("partner-invite")
    }
}

/// Under the cat's portrait in the header: once a day the cat asks for the partner, with Invite one tap away.
struct CatAskBubble: View {
    let wait: PartnerWait
    let cat: String
    /// `PartnerWords.subject`: "Ilya", "your partner".
    let partner: String

    @Environment(\.haptics) private var haptics

    var body: some View {
        askBubble
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var askBubble: some View {
        SpeechBubble(tail: .top(x: Self.portraitCentre)) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(CatAsk.line(day: wait.today, partner: partner))
                    .font(.ourioCallout.weight(.semibold))
                    .foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.s) {
                    inviteButton(title: String(localized: "Invite")) {
                        haptics.play(.confirm)
                        wait.askAccepted()
                    }
                    .accessibilityIdentifier("cat-ask-invite")
                    SecondaryButton(String(localized: "Not now"), fullWidth: false, style: .quiet) {
                        haptics.play(.selection)
                        wait.askDeclined()
                    }
                    .accessibilityIdentifier("cat-ask-not-now")
                }
            }
            // The bubble always as wide as `bubbleWidth`, so its tail lands under the portrait at its trailing end.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: Self.bubbleWidth)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(cat) says")
    }

    @ViewBuilder private func inviteButton(title: String, action: @escaping () -> Void) -> some View {
        if wait.isGettingCode {
            ProgressView()
                .tint(Ink.accentText)
                .frame(minWidth: Size.control, minHeight: Size.control)
                .accessibilityLabel("Getting your code")
        } else {
            PillButton(title, symbol: "paperplane.fill", action: action)
        }
    }

    private static let bubbleWidth: CGFloat = 320
    /// The middle of the cat's portrait above the line, from the bubble's leading edge: the portrait is a header
    /// control at the row's trailing end, where the bubble ends too.
    private static let portraitCentre: CGFloat = bubbleWidth - Size.control / 2
}


/// Feeds `PartnerWait` what Home knows: whether the account waits for a partner, the app's comings and goings, the
/// cat's care and whether the screen is clear. Its own modifier, so Home's body stays within the type-checker's time.
struct PartnerWaiting: ViewModifier {
    let wait: PartnerWait
    let session: ServerSession?
    let events: EventReporter
    let waits: Bool
    let clear: Bool
    let carePulse: Int
    let cat: String
    let partner: String

    @Environment(\.scenePhase) private var scenePhase

    /// How long a clear screen stays clear before the cat speaks, as the hints wait for a screen to settle.
    private static let settle = Duration.seconds(1.5)

    func body(content: Content) -> some View {
        content
            .onChange(of: session.map(ObjectIdentifier.init), initial: true) {
                wait.events = events
                wait.session = session
            }
            .onChange(of: waits, initial: true) { _, waits in wait.waiting(waits) }
            .onChange(of: scenePhase, initial: true) { _, phase in phaseChanged(phase) }
            .onChange(of: carePulse) { wait.cared() }
            .onChange(of: clear, initial: true) { _, clear in
                wait.screenClear = clear
                if !clear { wait.screen(clear: false) }
            }
            .onChange(of: session?.pairing.state) { wait.pairingChanged() }
            .task(id: wait.isDue) { await speakWhenClear() }
            .sheet(isPresented: Binding(get: { wait.showsPairing }, set: { wait.pairingShown($0) })) {
                if let session {
                    PairingSheet(model: session.pairing, server: session.baseURL) { session.pairingFinished() }
                }
            }
    }

    private func phaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active: wait.opened()
        case .background: Task { await wait.planReminder(cat: cat, partner: partner) }
        case .inactive: break
        @unknown default: break
        }
    }

    /// A sheet of the cat's own (her care, her games) is presented outside Home's state, so the window is asked too.
    private func speakWhenClear() async {
        while wait.isDue {
            guard (try? await Task.sleep(for: Self.settle)) != nil else { return }
            if wait.screenClear, !Hints.keyWindowIsPresenting() { wait.screen(clear: true) }
        }
    }
}
