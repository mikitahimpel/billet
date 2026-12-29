import Wire
import FeatureOnboarding
import FeatureShop
import FeatureStory
import StoryInterface
import FeatureUs
import DecorInterface
import FeatureDecor
import FeatureGames
import FeatureMischief
import KitchenInterface
import FeatureSchool
import FeatureMood
import MomentsInterface
import MoodInterface
import Observation
import WidgetInterface
import WidgetUI
import Persistence
import Pet
import ProfileInterface
import ShopInterface
import RoomInterface
import SwiftUI
import Transport
import Design
import UsInterface
import WidgetBridge
import WidgetKit

nonisolated enum HomeTab: CaseIterable, Sendable {
    case world, moments, shop, us
}

enum RoomKind: CaseIterable {
    case home, city

    /// The two rooms of the home: the one with the cat tree and the rug, and the one with the bed and the big window.
    var title: String { self == .home ? "Living room" : "Bedroom" }

    /// Stable suffix of the menu item's accessibility identifier, whatever the room is called.
    var identifier: String { self == .home ? "Room" : "City" }

    var symbol: String { self == .home ? "sofa.fill" : "bed.double.fill" }

    var scene: RoomScene { self == .home ? .home : .city }
}

enum MomentsMode {
    case photos, board
}

struct PinRoute: Identifiable {
    let id: UUID
}

struct Mood: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String
    let tint: Color
}

/// `HomeView` builds them; nothing below it makes its own. The couple, wallet, Us tab, moments and moods live
/// in the app group so the widgets read the same data.
struct HomeStores {
    let profile: CoupleStore
    let wallet: WalletStore
    let us: UsStore
    let partnerMoods: MoodStore
    let streak: StreakStore
    let moments: MomentStore
    let notes: NoteStore
    let rooms: RoomsChoice
    let care: CatCare
    let shop: ShopModel
    let gifts: GiftsModel
    let lists: ListsModel
    let journal: Journal
    let decor: DecorStore
    let decorSync: DecorSync
    let story: CaseStore
    let storyLink: StoryLink
    let events: EventReporter
    let mischief: MischiefModel
    let school: SchoolStore
    let schoolLink: SchoolLink

    /// `directory` is the App Group in the app; every file-backed store below keeps its files there.
    static func live(
        events: EventReporter, haptics: Haptics = .setting, directory: URL, now: @escaping () -> Date = { .now }
    ) -> HomeStores {
        #if DEBUG
        LandingDemo.prepare()
        #endif
        let profile = CoupleStore(directory: directory)
        let wallet = WalletStore(directory: directory)
        let streak = StreakStore(directory: directory)
        let moments = MomentStore(directory: directory)
        let notes = NoteStore(directory: directory)
        let care = CatCare(wallet: wallet, streak: streak, events: events)
        let shop = ShopModel(wallet: wallet, couple: profile, care: care, events: events, now: now) {
            CatProfile.name()
        }
        let us = UsStore(directory: directory) { shop.earn($0) }
        let mischief = MischiefModel.live(profile: profile, events: events)
        let members: GiftsModel.Members = { profile.couple.pair.map { (profile.couple.viewer, $0.users) } }
        let decorSync = DecorSync()
        let decor = DecorStore.decor(
            DecorServices(
                storage: decorStorage(directory: directory),
                feedback: { feedback in
                    switch feedback {
                    case .placed, .slid, .swapped, .reset: haptics.play(.confirm)
                    case .blocked, .rejected, .noRoomToTurn, .lastRest: haptics.play(.wrong)
                    }
                },
                share: { [weak decorSync] in decorSync?.push($0) }, events: events))
        decorSync.store = decor
        let storyLink = StoryLink()
        let story = CaseStore.story(
            StoryServices(
                client: StoryClient(
                    fetch: { await storyLink.client.fetch() },
                    mark: { await storyLink.client.mark($0, $1, $2) }),
                now: StoryClock.now,
                events: events))
        let schoolLink = SchoolLink()
        let school = SchoolStore.school(
            SchoolServices(
                client: SchoolClient(
                    fetch: { await schoolLink.client.fetch() },
                    teach: { await schoolLink.client.teach($0, $1) },
                    send: { await schoolLink.client.send($0) }),
                stage: schoolLink.stage, events: events))
        #if DEBUG
        LandingDemo.seed(profile: profile, wallet: wallet, moments: moments, us: us)
        #endif
        return HomeStores(
            profile: profile, wallet: wallet, us: us, partnerMoods: MoodStore(directory: directory), streak: streak,
            moments: moments, notes: notes, rooms: RoomsChoice(), care: care, shop: shop,
            gifts: GiftsModel(us: us, members: members), lists: ListsModel(us: us, members: members),
            journal: Journal(moments: moments, notes: notes, streak: streak, couple: profile) { shop.earn($0) },
            decor: decor, decorSync: decorSync, story: story, storyLink: storyLink, events: events,
            mischief: mischief, school: school, schoolLink: schoolLink)
    }

    /// `-uitestFreshRoom YES` starts from the room as it first was and keeps no change: a Simulator keeps the App
    /// Group between UI tests, so a piece one test turned or moved would stand elsewhere for the next.
    private static func decorStorage(directory: URL) -> DecorStorage {
        guard UserDefaults.standard.bool(forKey: "uitestFreshRoom") else {
            return .appGroup(.directory(directory))
        }
        return DecorStorage(load: { nil }, save: { _ in })
    }
}

/// The tab, the room and the open sheets; data and rules live in the stores it is given.
@Observable
final class HomeState {
    /// Named in onboarding, or by the pair's room for whoever joined; Mochi until then.
    var petName: String {
        _ = catNameRead
        return CatProfile.name()
    }
    /// Bumped when the room may have renamed her, so what shows `petName` reads it again.
    private var catNameRead = 0
    /// How the cat is worded, as the pair chose; `they` until then. Read from the app group again after the room is
    /// synced, since the partner may have chosen.
    private(set) var pronouns = CatProfile.pronouns()
    /// Takes a choice made on the cat's sheet: kept for the widgets, and told to the room by `sendPronouns`.
    @ObservationIgnored var sendPronouns: () -> Void = {}
    /// Tells the room the name given on the cat's sheet.
    @ObservationIgnored var sendName: () -> Void = {}
    var tab: HomeTab = .world
    /// Set by `openShop`; the Shop scrolls or opens there, then clears it.
    var shopFocus: ShopFocus?
    /// The Shop's shelf; its chips sit in the header, the page under them shows it.
    var shopCategory: ShopCategory = .today

    func openShop(_ focus: ShopFocus) {
        shopFocus = focus
        tab = .shop
    }

    func choosePronouns(_ choice: CatPronouns) {
        guard choice != pronouns || CatProfile.chosenPronouns() == nil else { return }
        pronouns = choice
        CatProfile.setPronouns(choice)
        WidgetCenter.shared.reloadAllTimelines()
        sendPronouns()
    }

    /// A name the room accepts (`CatName.clean`), kept for the widgets and told to the room by `sendName`.
    func renameCat(_ raw: String) {
        guard let name = CatName.clean(raw), name != petName else { return }
        CatProfile.store.set(name, forKey: CatProfile.nameKey)
        catNameRead += 1
        WidgetCenter.shared.reloadAllTimelines()
        sendName()
    }

    /// After the room was read: the partner's choice is this phone's too.
    /// Also reads her name again: the room's sync may have changed both.
    func refreshPronouns() {
        catNameRead += 1
        let current = CatProfile.pronouns()
        if current != pronouns {
            pronouns = current
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Opens the World with its pieces arranged, `item` chosen when given: the Shop's Place and the purchase's
    /// Place now.
    func decorate(_ item: String? = nil) {
        tab = .world
        room = .home
        // The view tells the machine about the room a pass later; said first, the piece goes where the player will look.
        decor.send(.roomChanged(.living))
        decor.send(.opened(item: item))
    }

    var room: RoomKind = .home
    var showsProfile = false {
        didSet { if showsProfile, !oldValue { events(.profileOpened) } }
    }
    /// Settings › Labs asks Home to play every animation; Home takes the request and clears it.
    var showcaseRequested = false
    var showsInbox = false
    /// An invite link opened after onboarding: Home's pairing sheet opens with its code.
    var invitedCode: String?
    /// Asks the World tab to open the cat's sheet, as an Inbox row does.
    var showsPetSheet = false
    /// A shop item opened from outside the Shop, such as an Inbox row.
    var openedShopItem: FeatureShop.ShopItem?
    /// The Us tab's open sheet; widgets deep-link into it.
    var usRoute: UsView.Route?
    /// The open note composer; the Add menu and the new-note deep link set it.
    var composingNote: NoteComposer.Mode?
    /// The lock-screen drawing is open; the Add menu's Draw and a drawing widget's tap set it.
    var drawing = false
    var openedPin: PinRoute? {
        didSet {
            guard let id = openedPin?.id, id != oldValue?.id, notes.notes.contains(where: { $0.id == id }) else { return }
            events(.noteOpened, detail: "app")
        }
    }
    var momentsMode: MomentsMode = .photos
    /// The Inbox row opened before its note or photo reached this phone.
    @ObservationIgnored var awaitedTarget: ActivityTarget?

    let moods = [
        Mood(title: "Happy", symbol: "heart.fill", tint: Color(hex: 0xFF7A93)),
        Mood(title: "Rested", symbol: "bolt.fill", tint: Color(hex: 0xFFC94A)),
        Mood(title: "Full", symbol: "fork.knife", tint: Color(hex: 0xF3A25E)),
        Mood(title: "Curious", symbol: "sparkles", tint: Color(hex: 0xFFD76A)),
    ]

    let profile: CoupleStore
    let us: UsStore
    /// Mostly left from the widget.
    let partnerMoods: MoodStore
    /// See docs/love-streak.md.
    let streak: StreakStore
    /// Pinned moments hang as polaroids on the room wall.
    let moments: MomentStore
    let notes: NoteStore
    /// The `rooms` experiment, see docs/experiments.md.
    let rooms: RoomsChoice
    let care: CatCare
    let shop: ShopModel
    let decor: DecorStore
    let decorSync: DecorSync
    let story: CaseStore
    let storyLink: StoryLink
    let gifts: GiftsModel
    let lists: ListsModel
    let journal: Journal
    @ObservationIgnored private let wallet: WalletStore
    @ObservationIgnored let events: EventReporter
    /// Hide and seek with the toy mouse; see docs/mischief.md.
    let mischief: MischiefModel

    /// The cat school; see docs/cat-school.md.
    let school: SchoolStore
    let schoolLink: SchoolLink

    /// The `cat-school` flag is on for this pair, and there is a partner to teach the cat with.
    var schoolOn: Bool {
        rooms.isOn(.catSchool) && profile.couple.catPair != nil
    }

    /// The `mischief` flag is on for this pair, and there is a partner to play with.
    var mischiefOn: Bool {
        rooms.isOn(.mischief) && profile.couple.catPair != nil
    }

    /// The `kitchen` flag is on for this pair (docs/kitchen-cooking.md). Off, nothing of the kitchen shows.
    var kitchenOn: Bool {
        #if DEBUG
        if KitchenLaunch.on { return true }
        #endif
        return rooms.isOn(.kitchen)
    }

    /// The pair's cooking: the table of dishes, and whether its sheet is open.
    let kitchen = KitchenModel()
    var kitchenOpen = false

    /// The appliances the pair bought in the Shop.
    var ownedAppliances: Set<Appliance> {
        #if DEBUG
        if KitchenLaunch.ownsAll { return Set(Appliance.allCases) }
        #endif
        return Set(Appliance.allCases.filter { shop.owned.contains(ShopOrder.applianceID($0.rawValue)) })
    }

    init(stores: HomeStores) {
        mischief = stores.mischief
        school = stores.school
        schoolLink = stores.schoolLink
        profile = stores.profile
        us = stores.us
        partnerMoods = stores.partnerMoods
        streak = stores.streak
        moments = stores.moments
        notes = stores.notes
        rooms = stores.rooms
        care = stores.care
        shop = stores.shop
        gifts = stores.gifts
        lists = stores.lists
        journal = stores.journal
        decor = stores.decor
        decorSync = stores.decorSync
        story = stores.story
        storyLink = stores.storyLink
        wallet = stores.wallet
        events = stores.events
        #if DEBUG
        // For screenshots: `-shotMoments photos` or `board` opens Moments in that mode, `-shotMoment 0` opens that photo.
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "shotMoments") {
        case "photos": tab = .moments
        case "board":
            tab = .moments
            // After launch, so Home sees the change and builds the board room.
            Task {
                try? await Task.sleep(for: .seconds(2))
                momentsMode = .board
            }
        default: break
        }
        // For screenshots: `-shopCoins 20` sets the balance and `-shopOwned lamp,rug` what the couple owns.
        if defaults.object(forKey: "shopCoins") != nil {
            let coins = defaults.integer(forKey: "shopCoins")
            wallet.update { $0.coins = coins }
        }
        if let owned = defaults.string(forKey: "shopOwned") {
            wallet.update { $0.owned = Set(owned.split(separator: ",").map(String.init)) }
        }
        // For the landing's screenshots: `-landingGo us|calendar|list|groceries|places|pet|shop|drawing|profile` opens that screen.
        switch defaults.string(forKey: "landingGo") {
        case "us": tab = .us
        case "calendar":
            tab = .us
            usRoute = .calendar
        case "list":
            tab = .us
            if let watch = us.lists.first(where: { $0.kind == .watch }) { usRoute = .list(watch.id) }
        case "shop": tab = .shop
        case "pet":
            // After launch: the pet's view reacts to a change, not to a value it starts with.
            Task {
                try? await Task.sleep(for: .seconds(3))
                showsPetSheet = true
            }
        case "groceries":
            tab = .us
            if let list = us.lists.first(where: { $0.kind == .groceries }) { usRoute = .list(list.id) }
        case "places":
            tab = .us
            if let list = us.lists.first(where: { $0.kind == .travel }) { usRoute = .list(list.id) }
        case "drawing": drawing = true
        case "profile": showsProfile = true
        default: break
        }
        if defaults.object(forKey: "shotMoment") != nil, moments.moments.indices.contains(defaults.integer(forKey: "shotMoment")) {
            tab = .moments
            openedPin = PinRoute(id: moments.moments[defaults.integer(forKey: "shotMoment")].id)
        }
        #endif
    }

    var partners: (String, String) { (profile.couple.partners[0], profile.couple.partners[1]) }
    var daysTogether: Int? { profile.couple.daysTogether() }
    var togetherSince: Date? { profile.couple.pairedSince }

    /// Which partner is holding the phone: the signed-in user once paired, a switch on the Us tab before that.
    var viewer: String {
        get { profile.couple.viewer }
        set { profile.setViewer(newValue) }
    }
    var otherPartner: String { profile.couple.other }
    /// The other partner in a sentence: their name, or "your partner" while this phone lacks it.
    var partnerWords: PartnerWords { profile.partnerWords }

    /// Follows the pair's room once paired; nil keeps check-ins on this phone.
    var moodSync: MoodSync?

    /// Shows at once here and goes to the partner through the room.
    func setMood(_ mood: PartnerMood, note: String? = nil) {
        partnerMoods.set(mood, note: note, for: viewer)
        streak.record()
        guard let sync = moodSync, let check = partnerMoods.latest[viewer] else { return }
        Task { await sync.share(check) }
    }

    /// Back in the foreground: pick up what the widgets changed and let Mochi feel the pets from outside the app.
    /// `reloading` false skips reading the stores again, for launch, where they were read a moment ago.
    /// An unpaired phone shows the coins its account keeps; the next pair's room adds them to its own.
    func keepCoins(_ coins: Int) {
        wallet.update { $0.coins = coins }
    }

    func refresh(reloading: Bool = true) {
        if reloading {
            profile.reload()
            wallet.reload()
            partnerMoods.reload()
            us.reload()
            moments.reload()
            notes.reload()
            streak.reload()
        }
        var activity = WidgetActivity.load()
        let pets = activity.takePendingPets()
        guard pets > 0 else { return }
        activity.save()
        for _ in 0..<min(pets, 5) { care.pet(fromWidget: true) }
    }

    /// The meals given from a widget since the last look, for her room to serve.
    func takeWidgetFeeds() -> Int {
        var activity = WidgetActivity.load()
        let feeds = activity.takePendingFeeds()
        if feeds > 0 { activity.save() }
        for _ in 0..<min(feeds, 2) { events(.widgetButtonTapped, detail: "treat") }
        return min(feeds, 2)
    }

    /// Deletes every store's files from the app group (or Documents) and this phone's preferences; the caller starts
    /// over with a fresh HomeState. The account stays: its record shares the folder, and its token in the Keychain
    /// would otherwise outlive it, signing the phone out halfway.
    static func eraseAll() {
        // Pending writes would otherwise land after the files are gone.
        SharedFile.flush()
        let files = FileManager.default
        for url in (try? files.contentsOfDirectory(at: AppGroup.container, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent != AccountStore.recordName {
            try? files.removeItem(at: url)
        }
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
        CatProfile.store.removeObject(forKey: CatProfile.nameKey)
        CatProfile.store.removeObject(forKey: CatProfile.pronounsKey)
        CatProfile.store.removeObject(forKey: CatProfile.coatKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Leaving the app: the widgets redraw from what was saved here.
    func didEnterBackground() {
        SharedFile.flush()
        CatProfile.store.set(CatCoat.current().rawValue, forKey: CatProfile.coatKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func open(_ link: DeepLink) {
        switch link {
        case .room: tab = .world
        case .moments: tab = .moments
        case .us: tab = .us
        case .calendar: showUs(.calendar)
        case .dates: showUs(.dates)
        case .newNote:
            tab = .moments
            composingNote = .write
        case .draw: drawing = true
        case .inbox: showsInbox = true
        case .list(let id): showUs(us.list(id) == nil ? nil : .list(id))
        case .invite(let code):
            // Before onboarding is done, the link is its code page's.
            if UserDefaults.standard.bool(forKey: OnboardingFlow.doneKey) { invitedCode = code }
        case .shopInk(let id): openShop(.ink(id))
        }
    }

    private func showUs(_ route: UsView.Route?) {
        tab = .us
        usRoute = route
    }
}
