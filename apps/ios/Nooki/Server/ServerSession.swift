import BilletKit
import FeatureCanvas
import FeatureInbox
import FeatureShop
import Foundation
import FeatureMoments
import FeaturePuzzles
import FeatureQuiz
import FeatureRecap
import FeatureOnboarding
import FeatureUs
import FeaturePairing
import MomentsInterface
import Observation
import WidgetInterface
import WidgetUI
import Payments
import Persistence
import PuzzlesInterface
import RoomInterface
import ServerSync
import SwiftUI
import Transport
import UsInterface
import Wire

/// The phone's place on the billet server: the anonymous sign-in, pairing with the partner, and whether this
/// account has a partner. One per launch, and none at all in a build without a server.
@MainActor
@Observable
final class ServerSession {
    let signIn: AnonymousSignInModel
    /// Whether this account is linked to an Apple ID, and linking it from the Profile.
    let appleLink: AppleLinkModel
    /// Replaced after a finished pairing, so the next one starts from the choice again.
    private(set) var pairing: PairingModel
    /// Learned by pairing or from the server (`watchPair()`); the saved record keeps it across launches.
    private(set) var isPaired: Bool
    /// Why the last pair ended when the partner ended it, as the server says; nil until it is asked, or when it
    /// says nothing.
    private(set) var partnerLeft: PartnerLeft?
    /// How the partner ended the last pair, until this phone has said so once; the server keeps it while unpaired.
    private(set) var pairEndNotice: PairEnded?
    /// What this account keeps for its next pair, as the server last said while it was unpaired.
    private(set) var kept: KeptShare?
    /// Dev server only; nil without dev tools and until `checkDemoPartner()` has asked.
    private(set) var demoPartner: Bool?
    /// Whether the partner's phone has the Drawing widget, as the server last said; nil until it has, or when it
    /// says nothing (an older server). Kept across launches, so the canvas can say it offline.
    private(set) var partnerHasDrawingWidget: Bool?
    let inbox: InboxModel
    /// Nil until this account has a partner.
    private(set) var reactions: ReactionsModel?
    /// `unpaired` until this account has a partner.
    private(set) var whoKnows: WhoKnowsModel
    /// `unpaired` until this account has a partner.
    private(set) var drawGuess: DrawGuessModel
    /// The chest's Plus games and their access for the pair; made again when the pair changes.
    private(set) var playAccess: Store<PlayAccessMachine>
    /// The couple quiz, made on first use; the server keeps it closed until it is offered to this account.
    @ObservationIgnored private var quizModel: QuizModel?
    @ObservationIgnored private var recapModel: RecapModel?
    /// The feature modules' models, made on first use in `AppModules` order.
    @ObservationIgnored private var moduleModels: [any AppModule]?
    @ObservationIgnored private var inboxLink: InboxLink?
    /// What the room last said of the partner on this socket.
    private var partnerPresence: PartnerPresence = .away
    /// The partner has the app open; false while this phone's socket is down.
    var partnerHere: Bool { partnerPresence != .away && inboxLink?.isConnected == true }
    @ObservationIgnored private let photoReceiving = PhotoReceiving()
    @ObservationIgnored private let textReceiving = PhotoReceiving()
    /// Set each time the socket is followed.
    @ObservationIgnored private var photos: PhotoSync?
    @ObservationIgnored private var texts: TextNoteSync?
    @ObservationIgnored private weak var shop: ShopModel?
    @ObservationIgnored private weak var lists: ListsModel?
    /// Set each time the socket is followed.
    @ObservationIgnored private var moods: (@MainActor (PartnerCheckIn) -> Void)?
    /// Set each time the socket is followed.
    @ObservationIgnored private weak var streak: StreakStore?
    /// Set each time the socket is followed; holds the last entry.
    @ObservationIgnored private var catEntry: (@MainActor (CatEntry) -> Void)?
    @ObservationIgnored private var lastCatSeq: (@MainActor () -> Int?)?
    /// Set each time the socket is followed.
    @ObservationIgnored private var socketOpened: (@MainActor () -> Void)?
    /// Set each time the socket is followed.
    @ObservationIgnored private var catSaved: (@MainActor () -> Void)?
    /// Set each time the socket is followed: the partner opened the app, where they may have just named themselves.
    @ObservationIgnored private var partnerCame: (@MainActor () -> Void)?
    /// Set by the open Pick tonight screen; nil while it is closed.
    @ObservationIgnored var matches: (@MainActor (PickMatch) -> Void)?
    /// The socket's puzzle frames, for the game screen open.
    @ObservationIgnored let puzzles = PuzzleRelay()

    @ObservationIgnored private let backend: Backend
    @ObservationIgnored let payments: (any Payments)?

    /// Where `CatLife` reads when this phone entered the partner's code, and where the Us cards keep their words.
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let pastPairs: PastPairs?
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    /// `pastPairs` takes a pair's notes and moments when it ends, and a joiner's own when they join; nil keeps them.
    init(backend: Backend, defaults: UserDefaults = .standard, pastPairs: PastPairs? = nil,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.backend = backend
        self.defaults = defaults
        self.pastPairs = pastPairs
        self.sleep = sleep
        signIn = AnonymousSignInModel(api: backend.api, keys: backend.keys, accounts: backend.accounts)
        appleLink = AppleLinkModel(api: backend.api)
        pairing = PairingModel(api: backend.api, invites: Self.invites(defaults))
        let saved = try? backend.accounts.load()
        hadSavedAccount = saved != nil
        isPaired = saved?.record.isPaired ?? false
        #if DEBUG
        // For screenshots: `-inboxFixture YES` fills the Inbox from the local fixture instead of the server.
        inbox = InboxFixture.fromLaunch() ?? InboxModel(api: backend.api)
        #else
        inbox = InboxModel(api: backend.api)
        #endif
        payments = AppPayments.make(backend.purchases)
        whoKnows = Self.whoKnowsModel(backend, paired: saved?.record.isPaired ?? false)
        drawGuess = Self.drawGuessModel(backend, paired: saved?.record.isPaired ?? false)
        playAccess = PlayPlace.accessStore(backend.api)
        if isPaired { reactions = Self.reactionsModel(backend) }
        partnerHasDrawingWidget = defaults.object(forKey: Self.partnerDrawingWidgetKey) as? Bool
    }

    nonisolated static let partnerDrawingWidgetKey = "pair.partnerHasDrawingWidget"

    private static func whoKnowsModel(_ backend: Backend, paired: Bool) -> WhoKnowsModel {
        let userID = paired ? (try? backend.accounts.load())?.record.userID : nil
        return WhoKnowsModel(sync: userID == nil ? nil : .live(backend.api), viewer: userID.map(UserId.init),
                             catalog: GuessCatalog.current?.questions ?? [])
    }

    private static func drawGuessModel(_ backend: Backend, paired: Bool) -> DrawGuessModel {
        let userID = paired ? (try? backend.accounts.load())?.record.userID : nil
        return DrawGuessModel(sync: userID == nil ? nil : .live(backend.api), viewer: userID.map(UserId.init),
                              words: .bundled)
    }

    nonisolated private static let reactionsKey = "moments.reactions"

    /// Starts from what this phone last saved.
    private static func reactionsModel(_ backend: Backend) -> ReactionsModel? {
        guard let userID = (try? backend.accounts.load())?.record.userID else { return nil }
        let saved = UserDefaults.standard.data(forKey: reactionsKey)
            .flatMap { try? JSONDecoder().decode(ReactionsMachine.Saved.self, from: $0) }
        return ReactionsModel(api: backend.api, viewer: UserId(userID), saved: saved ?? .init()) { saved in
            UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: reactionsKey)
        }
    }

    var onboarding: OnboardingClient { backend.onboarding }
    var catEvents: CatEventsClient { backend.catEvents }
    var streakRemote: StreakRemote { backend.streak }
    var api: APIClient { backend.api }
    var baseURL: URL { backend.baseURL }
    var plus: PlusClient { .live(backend.purchases) }
    var webClaim: WebClaimClient { backend.webClaim }

    /// One quiz for the session, so the Us card and its sheet share what was answered.
    func quiz(events: EventReporter) -> QuizModel {
        if let quizModel { return quizModel }
        let model = QuizModel(client: backend.quiz, events: events, memory: cardMemory("quiz"))
        quizModel = model
        return model
    }

    /// One recap for the session, so the Us card and its sheet share the week.
    func recap(events: EventReporter) -> RecapModel {
        if let recapModel { return recapModel }
        let model = RecapModel(
            client: backend.recap, events: events, memory: cardMemory("recap"),
            reportedWeek: .stored(in: defaults, key: "usCard.recap.reportedWeek"))
        recapModel = model
        return model
    }

    /// One model per feature module for the session, so its card, its play line and its sheet share one state.
    func modules(events: EventReporter) -> [any AppModule] {
        if let moduleModels { return moduleModels }
        let made: [any AppModule] = backend.modules.map { http -> [any AppModule] in
            AppModules.all.map { entry -> any AppModule in
                let memory = ModuleMemory(card: cardMemory(entry.key), defaults: defaults, module: entry.key)
                return entry.make(http, events, memory)
            }
        } ?? []
        moduleModels = made
        return made
    }

    /// Where a Us card keeps what it last showed, so the tab draws it from the first frame.
    private func cardMemory(_ card: String) -> CardMemory {
        .stored(in: defaults, key: "usCard.\(card)")
    }
    #if DEBUG || LABS_YES
    var purchases: PurchasesClient { backend.purchases }
    #endif

    /// Sign-in is the only place an account is saved, and nothing removes one, so this is read once instead of from
    /// the Keychain on every check.
    @ObservationIgnored private let hadSavedAccount: Bool
    var isSignedIn: Bool { signIn.state == .signedIn || hadSavedAccount }

    /// Nil until this account has a partner. Resumes after the last note `seq` kept on this phone, so opening the
    /// canvas does not replay the couple's whole history.
    func liveRoom(defaults: UserDefaults = .standard) -> LiveRoom? {
        guard isPaired else { return nil }
        let accounts = backend.accounts
        let key = "draw.lastNoteSeq"
        let lastSeq = defaults.object(forKey: key) as? Int
        let sync = drawingSync
        return LiveRoom.live(
            baseURL: backend.baseURL, token: { (try? accounts.load())?.token }, lastSeq: lastSeq,
            onNote: { seq, note in
                defaults.set(seq, forKey: key)
                sync?.received(note, seq: seq)
            })
    }

    /// Live over the room socket while the app is in front; nothing without a partner.
    func followInbox(
        _ follows: Bool, photos: PhotoSync? = nil, texts: TextNoteSync? = nil, shop: ShopModel? = nil,
        lists: ListsModel? = nil, moods: (@MainActor (PartnerCheckIn) -> Void)? = nil, streak: StreakStore? = nil,
        cat: (@MainActor (CatEntry) -> Void)? = nil, lastCatSeq: (@MainActor () -> Int?)? = nil,
        opened: (@MainActor () -> Void)? = nil, catSaved: (@MainActor () -> Void)? = nil,
        partnerCame: (@MainActor () -> Void)? = nil
    ) {
        if follows, isPaired {
            // A follow without them keeps the ones the first follow gave.
            if let opened { socketOpened = opened }
            if let catSaved { self.catSaved = catSaved }
            if let partnerCame { self.partnerCame = partnerCame }
            catEntry = cat
            self.lastCatSeq = lastCatSeq
            self.photos = photos
            self.texts = texts
            self.shop = shop
            self.lists = lists
            self.moods = moods
            self.streak = streak
            if inboxLink == nil {
                let accounts = backend.accounts
                let inbox = inbox
                inboxLink = InboxLink(
                    baseURL: backend.baseURL, token: { (try? accounts.load())?.token },
                    lastSeq: UserDefaults.standard.object(forKey: PhotoSync.cursorKey) as? Int,
                    handlers: .init(
                        // A new note or drawing counts here first; the board pages its notes from its own cursor.
                        unread: { [weak self] in
                            inbox.unreadChanged($0)
                            Task { await self?.texts?.receive() }
                        },
                        photo: { [weak self] in Task { await self?.photos?.receive() } },
                        text: { [weak self] in Task { await self?.texts?.receive() } },
                        drawing: { [weak self] in self?.drawingSync?.received($1, seq: $0) },
                        reaction: { [weak self] in self?.reactions?.received($0) },
                        lastReactionRev: { [weak self] in self?.reactions?.lastRev },
                        shop: { [weak self] in self?.shop?.received($0) },
                        lists: { [weak self] in self?.lists?.received($0) },
                        mood: { [weak self] in self?.moods?($0) },
                        match: { [weak self] in self?.matches?($0) },
                        guessProgress: { [weak self] in self?.whoKnows.progressed(round: $0, answered: $1) },
                        guessRevealed: { [weak self] in self?.whoKnows.revealed(round: $0, reveal: $1, score: $2) },
                        riddle: { [weak self] in self?.drawGuess.changed($0) },
                        gameMoved: { [weak self] in self?.puzzles.received($0, $1, $2) },
                        gameCursor: { [weak self] in self?.puzzles.received($0, $1, cursor: $2) },
                        streak: { [weak self] in
                            self?.streak?.received(LoveStreak($0, you: (try? accounts.load())?.record.userID))
                        },
                        catEntry: { [weak self] in self?.catEntry?($0) },
                        lastCatSeq: { [weak self] in self?.lastCatSeq?() },
                        catSaved: { [weak self] in self?.catSaved?() },
                        presence: { [weak self] presence in
                            guard let self else { return }
                            let came = partnerPresence == .away && presence != .away
                            partnerPresence = presence
                            if came { partnerCame?() }
                            if presence == .away { puzzles.partnerAway?() }
                        },
                        opened: { [weak self] in
                            self?.socketOpened?()
                            self?.puzzles.online?()
                        },
                        reopening: { [weak self] in Task { await self?.confirmPair() } }))
            }
            inboxLink?.connect()
        } else {
            inboxLink?.disconnect()
            partnerPresence = .away
        }
    }

    /// The puzzles' room: the pair's on the server once paired, else this phone's own.
    func puzzleClient() -> PuzzleClient {
        guard isPaired else { return .local(LocalPuzzles.shared) }
        return .live(backend.api) { [weak self] message in
            await MainActor.run { self?.inboxLink?.send(message) }
        }
    }

    /// Who plays the puzzles on this phone: the account once paired, else this phone alone.
    var puzzlePlayer: String {
        guard isPaired, let userID = (try? backend.accounts.load())?.record.userID else { return LocalPuzzleRounds.me }
        return userID
    }

    /// Opens the followed socket again, so it asks for what this phone follows now.
    func reopenRoomSocket() {
        guard let inboxLink else { return }
        inboxLink.disconnect()
        inboxLink.connect()
    }

    /// The room's socket was heard from within `quietLimit`, or answers a ping; false while it is down or unfollowed.
    func roomSocketIsHealthy(quietLimit: Duration) async -> Bool {
        await inboxLink?.isHealthy(quietLimit: quietLimit) ?? false
    }

    /// Nil until this account has a partner.
    var drawingSync: DrawingSync? {
        isPaired ? DrawingSync.app(api: backend.api, accounts: backend.accounts) : nil
    }

    /// Nil until this account has a partner.
    func photoSync(moments: MomentStore, partner: String) -> PhotoSync? {
        guard isPaired else { return nil }
        return PhotoSync(api: backend.api, accounts: backend.accounts, moments: moments, partner: partner,
                         receiving: photoReceiving, defaults: .standard) { PhotoUpload(fileAt: $0) }
    }

    /// While the app is in front. Paired, it checks once that the server still has the pair. Unpaired, it asks once,
    /// since the partner may have entered the code while the app was closed. Only a phone showing an invite that has
    /// not run out keeps asking, through the pairing, as `PairingMachine.checkDelay` spaces it: the server limits
    /// how often the phones behind one address may ask. Returns once paired, cancelled, or no invite is out.
    func watchPair() async {
        guard isSignedIn else { return }
        guard !isPaired else { return await confirmPair() }
        guard pairing.nextCheck() != nil else { return await refreshPair() }
        while true {
            await checkInvite()
            guard !isPaired, let wait = pairing.nextCheck() else { return }
            do { try await sleep(wait) } catch { return }
        }
    }

    /// The shown invite's claim ends the pairing here as it would on the open sheet or invite page.
    private func checkInvite() async {
        let model = pairing
        model.tick()
        await model.settled()
        guard model === pairing, !isPaired, case .paired(let role) = model.state else { return }
        paired(nil, role: role, resetsPairing: false)
        Task { await learnPairID() }
    }

    /// Takes the pair the server has for this account; unpaired, offline or signed out, nothing changes. The
    /// pairing under way is left as it is, so an open pairing sheet still shows its own end.
    func refreshPair() async {
        guard !isPaired, let pair = try? await backend.api.pair(), !isPaired else { return }
        paired(pair.pairId.rawValue, role: foundRole, resetsPairing: false)
    }

    /// Who this phone was in a pair it found rather than made: the inviter only while it shows an invite. A claim
    /// whose answer was lost, or that is still out, leaves the pair to be found here, and its phone must not adopt
    /// a cat of its own.
    private var foundRole: PairRole {
        switch pairing.state {
        case .waiting: .inviter
        case .paired(let role): role
        case .choosing, .creating, .claiming: .joiner(pairID: nil)
        }
    }

    /// A pair the server no longer has, unpaired or deleted from the partner's phone, ends on this one too. Offline,
    /// it stays.
    func confirmPair() async {
        guard isPaired else { return }
        do {
            _ = try await backend.api.pair()
        } catch {
            guard error == .api(.notFound), isPaired else { return }
            pairEnded()
            await readPartnerLeft()
        }
    }

    /// Asked once the server has no pair for this account; offline, what was known stays.
    func readPartnerLeft() async {
        guard let account = try? await backend.api.account() else { return }
        partnerLeft = account.partnerLeft
        kept = account.kept
        let seen = defaults.integer(forKey: Self.pairEndedSeenKey)
        pairEndNotice = account.pairEnded.flatMap { $0.at > seen ? $0 : nil }
    }

    /// The notice of a pair's end shows once, though the server keeps it until the next pair.
    func pairEndedSeen() {
        guard let pairEndNotice else { return }
        defaults.set(pairEndNotice.at, forKey: Self.pairEndedSeenKey)
        self.pairEndNotice = nil
    }

    nonisolated static let pairEndedSeenKey = "pair.endedSeenAt"

    /// The pair as the server has it, this account first. `.api(.notFound)` once the server has no pair for it.
    func pair() async throws(TransportError) -> PairResponse {
        let pair = try await backend.api.pair()
        if partnerHasDrawingWidget != pair.partnerHasDrawingWidget {
            partnerHasDrawingWidget = pair.partnerHasDrawingWidget
            defaults.set(pair.partnerHasDrawingWidget, forKey: Self.partnerDrawingWidgetKey)
        }
        return pair
    }

    /// Keeps a changed catalog for the next launch; offline, the cards stay as they are.
    func refreshDateCatalog() async {
        guard let catalog = try? await backend.api.dateCatalog(),
              catalog.version != (DateCatalog.saved ?? DateCatalog.bundled)?.version else { return }
        SharedFile.write(catalog, to: DateCatalog.file)
    }

    /// Keeps changed questions for the next launch; offline, the round uses the saved or bundled ones.
    func refreshGuessCatalog() async {
        guard let catalog = try? await backend.api.guessCatalog() else { return }
        whoKnows.use(catalog.questions)
        guard catalog.version != GuessCatalog.current?.version else { return }
        SharedFile.write(catalog, to: GuessCatalog.file)
    }

    /// Nil until this account has a partner.
    var shopSync: ShopSync? {
        isPaired ? .live(backend.api) : nil
    }

    /// Nil until this account has a partner.
    var giftSync: GiftSync? {
        isPaired ? .live(backend.api) : nil
    }

    /// Nil until this account has a partner.
    var listSync: ListSync? {
        isPaired ? .live(backend.api) : nil
    }

    /// Nil until this account has a partner.
    var pickTonight: PickTonightSync? {
        isPaired ? .live(backend.api) : nil
    }

    /// Nil until this phone has signed in.
    var titles: TitleSource? {
        isSignedIn ? .live(backend.api) : nil
    }

    /// Nil until this account has a partner.
    func textSync(notes: NoteStore, partner: String) -> TextNoteSync? {
        guard isPaired else { return nil }
        return TextNoteSync(api: backend.api, accounts: backend.accounts, notes: notes, partner: partner,
                            defaults: .standard, receiving: textReceiving)
    }

    /// Asks the server about the demo partner. Any answer but the dev server's, offline included, hides the dev tools.
    func checkDemoPartner() async {
        guard isSignedIn else { return }
        demoPartner = try? await backend.api.demoPartner().paired
    }

    /// Dev server only; the server pairs the bot like a real partner.
    func pairWithDemoPartner() async throws(TransportError) {
        let pair = try await backend.api.createDemoPartner()
        paired(pair.pairId.rawValue, role: .inviter)
        demoPartner = true
    }

    /// Dev server only; also deletes the bot.
    func removeDemoPartner() async throws(TransportError) {
        try await backend.api.removeDemoPartner()
        pairEnded()
        demoPartner = false
    }

    /// What each phone saved of the couple stays on it.
    func unpair() async throws(TransportError) {
        try await backend.api.unpair()
        pairEnded()
        await readPartnerLeft()
    }

    /// Until this phone unblocks them in Settings: the two can't pair.
    func blockPartner() async throws(TransportError) {
        try await backend.api.blockPartner()
        pairEnded()
        await readPartnerLeft()
    }

    /// Whom this account blocked, newest first.
    func blocked() async throws(TransportError) -> [BlockedPerson] {
        try await backend.api.listBlocked().blocked
    }

    func unblock(_ person: UserId) async throws(TransportError) {
        try await backend.api.unblock(person)
    }

    /// `note` is the one note or photo the report is about, when there is one.
    func reportPartner(_ reason: ReportReason, note: NoteId? = nil, details: String?) async throws(TransportError) {
        try await backend.api.reportPartner(ReportPartnerRequest(reason: reason, noteId: note, details: details))
    }

    /// Asked at deletion rather than remembered, so a link made on another phone still gets its Apple token revoked.
    /// An account the server no longer knows has nothing to revoke.
    func isAppleLinked() async throws(TransportError) -> Bool {
        do {
            return try await backend.api.account().linked
        } catch {
            if error == .api(.unauthorized) { return false }
            throw error
        }
    }

    /// Deletes the account on the server, then forgets the session and the account key on this phone, so the next
    /// launch is a first launch. A linked account passes the code of a fresh Sign in with Apple, which the server
    /// revokes the Apple token with. A retry after a lost answer is refused as unauthorized, which means it is gone.
    func deleteAccount(appleAuthorizationCode: String? = nil) async throws(TransportError) {
        do {
            try await backend.api.deleteAccount(DeleteAccountRequest(appleAuthorizationCode: appleAuthorizationCode))
        } catch {
            guard error == .api(.unauthorized) else { throw error }
        }
        pairEnded()
        try? backend.accounts.clear()
        try? backend.keys.clear()
    }

    /// The note cursors belong to the pair's room: a new pair's room counts from its own start.
    static let pairCursorKeys = [PhotoSync.cursorKey, TextNoteSync.cursorKey, DrawingSync.cursorKey, "draw.lastNoteSeq"]

    /// The pair's notes and moments go to Past pairs before `isPaired` turns, so nothing reads them as the next
    /// pair's, the resend of unsent ones included.
    private func pairEnded() {
        pastPairs?.archive(.pair)
        pastPairs?.clearPairFiles()
        try? backend.accounts.setPaired(false, nil)
        CatLife.forgetJoin(in: defaults)
        for key in Self.pairCursorKeys { defaults.removeObject(forKey: key) }
        inboxLink?.disconnect()
        inboxLink = nil
        isPaired = false
        pairing = PairingModel(api: backend.api, invites: Self.invites(defaults))
        partnerPresence = .away
        reactions = nil
        whoKnows = Self.whoKnowsModel(backend, paired: false)
        drawGuess = Self.drawGuessModel(backend, paired: false)
        playAccess = PlayPlace.accessStore(backend.api)
    }

    /// Does nothing while the pairing is still under way. The server saying the account already has a
    /// partner means this phone's saved pairing is stale, so it is brought up to date.
    func pairingFinished() {
        switch pairing.state {
        case .paired(let role):
            let pairID: String? = switch role {
            case .inviter: nil
            case .joiner(let pairID): pairID
            }
            // What the joiner made alone stays theirs: it goes to Past pairs instead of to the new partner. The
            // inviter's goes to the partner, as onboarding's first doodle is meant to.
            if case .joiner = role { pastPairs?.archive(.beforePairing) }
            paired(pairID, role: role)
            if pairID == nil { Task { await learnPairID() } }
        case .choosing(failure: .alreadyPaired?, _):
            paired(nil, role: .inviter)
            Task { await learnPairID() }
        case .choosing, .creating, .waiting, .claiming: return
        }
    }

    /// The pair's id when the pairing didn't say it; the saved record keeps one it had.
    private func learnPairID() async {
        guard let pair = try? await backend.api.pair(), isPaired else { return }
        try? backend.accounts.setPaired(true, pair.pairId.rawValue)
    }

    /// A joiner's phone waits for the inviter's cat (`CatLife`). A nil `pairID` keeps the one the record has.
    private func paired(_ pairID: String?, role: PairRole, resetsPairing: Bool = true) {
        switch role {
        case .inviter: break
        case .joiner: CatLife.markJoined(in: defaults)
        }
        let kept = (try? backend.accounts.load())?.record.pairID
        try? backend.accounts.setPaired(true, pairID ?? kept)
        isPaired = true
        partnerLeft = nil
        reactions = Self.reactionsModel(backend)
        whoKnows = Self.whoKnowsModel(backend, paired: true)
        drawGuess = Self.drawGuessModel(backend, paired: true)
        playAccess = PlayPlace.accessStore(backend.api)
        if resetsPairing { pairing = PairingModel(api: backend.api, invites: Self.invites(defaults)) }
        Task { await registerPushTokens() }
    }

    /// A token belongs to the device, not the pair: sent from sign-in on, so the partner's first push after pairing
    /// finds one.
    func registerPushTokens() async {
        guard isSignedIn else { return }
        await DrawingSync.app(api: backend.api, accounts: backend.accounts).registerPushTokens()
    }

    var catNudges: CatNudgeSync { .app(api: backend.api) }

    /// The Drawing widget's token goes to the server while one is placed and is taken back once none is, so the
    /// partner's canvas can say whether a drawing reaches this Lock Screen.
    func syncDrawingWidgetToken(placed: Bool) async {
        guard isSignedIn else { return }
        await DrawingSync.app(api: backend.api, accounts: backend.accounts).syncWidgetToken(placed: placed)
    }

    nonisolated static let inviteKey = "pairing.shownInvite"

    /// The shown invite, in `defaults`.
    private static func invites(_ defaults: UserDefaults) -> InviteKeeper {
        nonisolated(unsafe) let defaults = defaults
        return InviteKeeper(
            load: { defaults.data(forKey: inviteKey).flatMap { try? JSONDecoder().decode(KeptInvite.self, from: $0) } },
            keep: { invite in
                guard let invite, let data = try? JSONEncoder().encode(invite) else {
                    return defaults.removeObject(forKey: inviteKey)
                }
                defaults.set(data, forKey: inviteKey)
            })
    }
}

extension ServerSession: UsServer {
    var hasFinishedSignIn: Bool { signIn.state == .signedIn }

    func pairingSheet() -> AnyView {
        AnyView(PairingSheet(model: pairing, server: baseURL) { [weak self] in self?.pairingFinished() })
    }
}
