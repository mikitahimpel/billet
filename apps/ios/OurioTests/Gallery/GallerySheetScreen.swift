import Design
import FeaturePairing
import FeaturePuzzles
import FeatureQuiz
import FeatureRecap
import FeatureShop
import FeatureTiers
import FeatureUs
import Foundation
import MomentsInterface
import Pet
import ProfileInterface
import PuzzlesInterface
import RoomInterface
import ShopInterface
import SwiftUI
import TiersInterface
import Transport
import UIKit
import UsInterface
import WidgetBridge
import WidgetUI
import Wire
@testable import Billet

/// The rest of the app's screens, each with fixed content and no server, drawn as the whole window. A sheet is
/// presented for real over a plain backdrop (or over the tab that opens it), so its detent shows: a fitted sheet is
/// as tall as the app makes it. Left out: the 3D room and the World home, the kitchen, the Plus menu (a system
/// menu, drawn only while a finger holds it) and the Shop's Today (it changes with the date).
enum GallerySheetScreen: String, CaseIterable, Sendable {
    case profile
    case settingsLabs = "settings-labs"
    case momentsPhotosEmpty = "moments-photos-empty"
    case momentsBoardEmpty = "moments-board-empty"
    case shopRoom = "shop-room"
    case shopItem = "shop-item"
    case shopSet = "shop-set"
    case usUnpaired = "us-unpaired"
    case usPaired = "us-paired"
    case dates
    case wishlists
    case calendar
    case sudokuIntro = "sudoku-intro"
    case sudokuBoard = "sudoku-board"
    case wayUpIntro = "wayup-intro"
    case wayUpBoard = "wayup-board"
    case checkersIntro = "checkers-intro"
    case checkersBoard = "checkers-board"
    case twoKeysIntro = "twokeys-intro"
    case twoKeysBoard = "twokeys-board"
    case tiersEmpty = "tiers-empty"
    case tiersCurrent = "tiers-current"
    case tiersRanking = "tiers-ranking"
    case tiersWaiting = "tiers-waiting"
    case tiersSideBySide = "tiers-sidebyside"
    case quizIntro = "quiz-intro"
    case quizQuestion = "quiz-question"
    case quizScale = "quiz-scale"
    case quizSaved = "quiz-saved"
    /// Your week with Plus: the counts and the lines it noticed.
    case recap
    case mood
    case cat
    case pairing
    /// The chest's sheet before the server has said anything of Plus, as every build before it.
    case playFree = "play-free"
    case playFirstFree = "play-first-free"
    case playLocked = "play-locked"
    case playPlus = "play-plus"
    case playLockedPage = "play-locked-page"

    enum Drawing {
        /// The content at its own height, the width of the phone.
        case fits
        /// A tab's page filling the window.
        case window
        /// A sheet over the window, drawn once it is up.
        case sheet
    }

    var drawing: Drawing {
        switch self {
        case .settingsLabs: .fits
        case .momentsPhotosEmpty, .momentsBoardEmpty, .shopRoom, .usUnpaired,
             .usPaired:
            .window
        case .profile, .shopItem, .shopSet, .dates, .wishlists, .calendar, .sudokuIntro, .sudokuBoard, .wayUpIntro,
             .wayUpBoard, .checkersIntro, .checkersBoard, .twoKeysIntro, .twoKeysBoard, .tiersEmpty, .tiersCurrent,
             .tiersRanking,
             .tiersWaiting, .tiersSideBySide, .quizIntro, .quizQuestion, .quizScale, .quizSaved, .recap, .mood, .cat,
             .pairing,
             .playFree,
             .playFirstFree, .playLocked, .playPlus, .playLockedPage:
            .sheet
        }
    }

    /// Labs at the largest text is taller than a WebP can be (16,383 px), so it is drawn at the two default sizes.
    func draws(_ variant: Snapshot.Variant) -> Bool {
        switch (self, variant) {
        case (.settingsLabs, .largestText): false
        default: true
        }
    }

    /// The screen with its models loaded, ready to be drawn.
    @MainActor func view() async -> AnyView {
        let home = Self.home()
        switch self {
        case .profile:
            return Self.sheet(ProfileHub(state: home) {})
        case .settingsLabs:
            // The Labs groups of Settings, the Modes among them, at their full height.
            return AnyView(
                VStack(alignment: .leading, spacing: Space.section) { LabsSections(state: home, session: nil) }
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.l)
                    .frame(maxWidth: .infinity)
                    .background(Ink.screen)
                    .defaultAppStorage(Self.freshStorage()))
        case .momentsPhotosEmpty:
            return Self.tab(MomentsView(state: home))
        case .momentsBoardEmpty:
            // The board's room is the 3D scene, which the gallery leaves out: its words and buttons on the ground.
            home.momentsMode = .board
            return Self.tab(MomentsView(state: home))
        case .shopRoom:
            return Self.shop(home, .room)
        case .shopItem:
            // The Shop's Debug launch value opens the sheet from its own `.sheet`, over a shelf that never changes.
            return Self.shop(home, .room, launch: ["shopItem": "armchair"])
        case .shopSet:
            return Self.shop(home, .room, launch: ["shopSet": "reading-nook"])
        case .usUnpaired:
            return Self.tab(UsView(state: GalleryUsHost(home: home, paired: nil)))
        case .usPaired:
            return Self.tab(UsView(state: GalleryUsHost(home: home, paired: await PairedCards.load(home))))
        case .dates:
            return Self.us(home, route: .dates)
        case .wishlists:
            return Self.us(home, route: .wishlists)
        case .calendar:
            return Self.us(home, route: .calendar)
        case .sudokuIntro:
            return Self.sheet(
                SudokuScreen(state: home, client: Self.puzzles(nil), me: Self.me, alone: true, relay: nil))
        case .sudokuBoard:
            let round = PuzzleRound(
                game: .sudoku, id: SudokuPuzzle.roundID(seed: Self.seed, level: .gentle), moves: [Self.start()])
            return Self.sheet(
                SudokuScreen(state: home, client: Self.puzzles(round), me: Self.me, alone: true, relay: nil))
        case .wayUpIntro:
            return Self.sheet(
                ShelfScreen(state: home, client: Self.puzzles(nil), me: Self.me, together: true, relay: nil))
        case .wayUpBoard:
            let round = PuzzleRound(game: .shelf, id: ShelfLevel.roundID(seed: Self.seed), moves: [Self.start()])
            return Self.sheet(
                ShelfScreen(state: home, client: Self.puzzles(round), me: Self.me, together: true, relay: nil))
        case .checkersIntro:
            return Self.sheet(
                CheckersScreen(state: home, client: Self.puzzles(nil), me: Self.me, together: true, relay: nil))
        case .checkersBoard:
            let round = PuzzleRound(
                game: .checkers, id: CheckersGame.roundID(seed: Self.seed),
                moves: [Self.start(args: [CheckersGame.First.starter.rawValue])])
            return Self.sheet(
                CheckersScreen(state: home, client: Self.puzzles(round), me: Self.me, together: true, relay: nil))
        case .twoKeysBoard:
            let round = PuzzleRound(
                game: .keys, id: KeysLock.roundID(seed: Self.seed, level: .gentle), moves: [Self.start()])
            return Self.sheet(
                KeysScreen(state: home, client: Self.puzzles(round), me: Self.me, together: true, relay: nil))
        case .twoKeysIntro:
            return Self.sheet(
                KeysScreen(state: home, client: Self.puzzles(nil), me: Self.me, together: true, relay: nil))
        case .tiersEmpty:
            return Self.tiers(await Self.tiers("empty"))
        case .tiersCurrent:
            // A game to rank, its sheet back on the overview: the game going on as its first page.
            let model = await Self.tiers("ranking")
            model.send(.backTapped)
            await model.settled()
            return Self.tiers(model)
        case .tiersRanking:
            return Self.tiers(await Self.tiers("ranking"))
        case .tiersWaiting:
            return Self.tiers(await Self.tiers("waiting"))
        case .tiersSideBySide:
            // Both lists in, the game is a past one: the overview opens it side by side.
            let model = await Self.tiers("sideBySide", game: TiersOpenGame.game)
            model.send(.pastTapped(TiersOpenGame.id))
            await model.settled()
            return Self.tiers(model)
        case .quizIntro:
            return Self.quiz(await Self.quiz("intro"))
        case .quizQuestion:
            let model = await Self.quiz("intro")
            model.send(.startTapped)
            return Self.quiz(model)
        case .quizScale:
            let model = await Self.quiz("intro")
            model.send(.startTapped)
            model.send(.answered(.single(option: "cook")))
            return Self.quiz(model)
        case .quizSaved:
            return Self.quiz(await Self.quiz("saved"))
        case .recap:
            let model = RecapModel(client: RecapDemo.client(plus: "active"))
            model.send(.appeared)
            await model.settled()
            return Self.sheet(
                RecapSheet(model: model, cat: "Mochi", gameTitle: { MiniGame(rawValue: $0)?.title }) {
                    AnyView(EmptyView())
                })
        case .mood:
            return Self.sheet(MoodPicker(state: home))
        case .cat:
            return Self.sheet(Self.catSheet)
        case .pairing:
            let model = PairingModel(api: .offline, now: Self.now)
            // The system Paste button is lit only while the pasteboard holds text: drawn with it empty.
            UIPasteboard.general.items = []
            return Self.sheet(PairingSheet(model: model, server: Self.server) {})
        case .playFree:
            return Self.play(home, .unknown)
        case .playFirstFree:
            return Self.play(home, .known(Self.playAccess(.freeGameLeft, checkers: .freeGameLeft)))
        case .playLocked:
            // The free board and match are played; the shelf and the lock are still to try.
            return Self.play(home, .known(Self.playAccess(.freeGameLeft, checkers: .locked, sudoku: .locked)))
        case .playPlus:
            return Self.play(home, .known(Self.playAccess(.plus, checkers: .plus, plus: .active)))
        case .playLockedPage:
            return Self.sheet(PlayLockedSheet(game: .checkers, state: home))
        }
    }

    /// The chest's sheet with the Plus games' access as given, nothing new from the partner.
    private static func play(_ home: HomeState, _ access: PlayAccessMachine.State) -> AnyView {
        let lines = PlayBoard(state: home, session: nil, access: access).lines
        return sheet(PlayTogetherSheet(
            lines: lines, opening: PlayOpening(fresh: [], explains: false), partner: home.partnerWords) { _ in })
    }

    /// Every Plus game at `rest`, but Checkers and Sudoku for two as given.
    private static func playAccess(
        _ rest: Wire.PlayAccess, checkers: Wire.PlayAccess, sudoku: Wire.PlayAccess? = nil,
        plus: PlayPlus = .offered
    ) -> PlayResponse {
        let games = Wire.PlayGame.allCases.map { game in
            let access = switch game {
            case .checkers: checkers
            case .sudoku: sudoku ?? rest
            case .shelf, .keys, .mischief, .story: rest
            }
            return PlayGameAccess(game: game, access: access)
        }
        return PlayResponse(plus: plus, games: games)
    }

    // MARK: Stages

    /// What a sheet stands on: a warm mid-tone, plain so the sheet's edge and the system's dimming both show.
    private static let backdrop = Color(red: 0.62, green: 0.46, blue: 0.34)

    private static func sheet(_ content: some View) -> AnyView {
        let storage = freshStorage()
        return AnyView(
            backdrop
                .ignoresSafeArea()
                .sheet(isPresented: .constant(true)) {
                    content
                        .defaultAppStorage(storage)
                        // A reveal or a board pops in on appear; drawn without animation it is always at rest.
                        .transaction { $0.animation = nil }
                })
    }

    private static func tab(_ page: some View) -> AnyView {
        AnyView(
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Ink.screen)
                .defaultAppStorage(freshStorage())
                .transaction { $0.animation = nil })
    }

    private static func shop(_ home: HomeState, _ shelf: ShopCategory, launch: [String: String] = [:]) -> AnyView {
        home.shopCategory = shelf
        return tab(ShopView(state: GalleryShopHost(home: home, launch: launch)))
    }

    /// A sheet of the Us tab, opened by its own route over the tab.
    private static func us(_ home: HomeState, route: UsView.Route) -> AnyView {
        home.usRoute = route
        return tab(UsView(state: GalleryUsHost(home: home, paired: nil)))
    }

    private static func tiers(_ model: TiersModel) -> AnyView {
        sheet(TiersSheet(model: model, partner: "Sam") { AnyView(EmptyView()) })
    }

    private static func quiz(_ model: QuizModel) -> AnyView {
        sheet(QuizSheet(model: model, partner: "Sam") { AnyView(EmptyView()) })
    }

    // MARK: Fixtures

    @MainActor private static func home() -> HomeState {
        // The Shop's daily deals change with the day; drawn on a fixed one, its shelves keep their prices.
        HomeState(stores: .live(events: .none, directory: scratchFolder(), now: { now }))
    }

    /// A Debug build's tier lists without a server, at one of its stages, its sheet's first page open.
    /// `game` stands in for the demo's game, when given.
    @MainActor private static func tiers(
        _ stage: String, game: (@Sendable (String) async throws(TransportError) -> TierGame)? = nil
    ) async -> TiersModel {
        var client = TiersDemo.client(stage: stage)
        if let game { client.game = game }
        let model = TiersModel(client: client)
        model.send(.appeared)
        await model.settled()
        model.send(.opened)
        await model.settled()
        return model
    }

    @MainActor private static func quiz(_ stage: String) async -> QuizModel {
        let model = QuizModel(client: QuizDemo.client(stage: stage))
        model.send(.appeared)
        await model.settled()
        return model
    }

    private static let me = LocalPuzzleRounds.me
    /// Every board is made from this seed, so it lays out the same on every run.
    private static let seed: UInt64 = 21

    private static func start(args: [Int] = []) -> PuzzleMove {
        PuzzleMove(id: "gallery-start", n: 1, by: me, kind: .start, args: args)
    }

    /// A phone alone with `round` kept, or with nothing yet so the game opens at its intro.
    private static func puzzles(_ round: PuzzleRound?) -> PuzzleClient {
        .local(LocalPuzzleRounds(saved: round.map { [$0.game: $0] } ?? [:]))
    }

    /// Mochi's sheet with her needs fixed; the care under the tiles and her day are left out, as they read the clock.
    @MainActor private static var catSheet: some View {
        BilletSheet("Mochi", size: .fit) {
            MochiSheetContent(
                name: "Mochi", pronouns: .she,
                status: CatStatus(
                    needs: PetNeeds(full: 0.3, rested: 0.9, loved: 0.75, playful: 0.55), mind: .exploring),
                level: 2, progress: 0.4, days: 2, care: { _ in }
            ) {
                PetPortrait(coat: .grey, size: 88)
            } extraCare: {
                EmptyView()
            }
        }
    }

    private static let server = URL(string: "https://gallery.invalid") ?? URL(fileURLWithPath: "/")

    private static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 20))
        ?? Date(timeIntervalSince1970: 1_762_801_200)

    private static func freshStorage() -> UserDefaults {
        let suite = "gallery.sheet-screen"
        UserDefaults().removePersistentDomain(forName: suite)
        return UserDefaults(suiteName: suite) ?? UserDefaults()
    }
}

/// The Debug demo's tier list game once both lists are in. The demo's own sideBySide stage answers with the
/// partner's progress as "done", which `TierProgress` (none, ranked) refuses, so the sheet would show its
/// "Couldn't reach Ourio" line instead.
nonisolated enum TiersOpenGame {
    static let id = "game-1"

    static let game: @Sendable (String) async throws(TransportError) -> TierGame = { _ throws(TransportError) in
        do {
            return try JSONDecoder().decode(TierGame.self, from: Data(json.utf8))
        } catch {
            throw .decoding
        }
    }

    private static let cards: [(id: String, word: String, emoji: String)] = [
        ("pizza", "Pizza", "🍕"), ("ramen", "Ramen", "🍜"), ("tacos", "Tacos", "🌮"), ("sushi", "Sushi", "🍣"),
        ("curry", "Curry", "🍛"), ("burgers", "Burgers", "🍔"), ("pasta", "Pasta", "🍝"), ("salad", "Salad", "🥗"),
        ("dumplings", "Dumplings", "🥟"), ("soup", "Soup", "🥣"), ("stir-fry", "Stir-fry", "🥢"),
        ("pancakes", "Breakfast for dinner", "🥞"),
    ]

    private static var json: String {
        let list = cards.map {
            #"{"id":"\#($0.id)","word":"\#($0.word)","picture":{"kind":"emoji","emoji":"\#($0.emoji)"}}"#
        }
        let mine = cards.enumerated().map { #""\#($0.element.id)":"\#(["s", "a", "b", "c", "d"][$0.offset % 5])""# }
        return """
            {"id":"\(id)","theme":{"ref":"dinners","title":"Dinners","emoji":"🍽️","cards":
            [\(list.joined(separator: ","))]},
            "startedBy":"me","startedAt":1,"openedAt":1700000000000,"state":"open","free":true,
            "guessCards":["pizza","ramen","tacos"],"mine":{"ranking":{\(mine.joined(separator: ","))},"guesses":[]},
            "partner":"ranked","result":{"partner":{"pizza":"s","ramen":"a","tacos":"b","sushi":"a","curry":"c",
            "burgers":"d","pasta":"b","salad":"c","dumplings":"s","soup":"d","stir-fry":"b","pancakes":"a"},
            "sameRow":["pizza","tacos","pasta"],"furthest":["burgers","soup"],
            "myGuesses":[{"card":"pizza","guessed":"s","actual":"s","right":true}],"partnerGuesses":[]}}
            """
    }
}

/// The couple quiz's and tier lists' cards as a paired phone shows them over the Games shelf, from the Debug
/// build's demo clients. The app shows them only with `-uitestUs paired` at launch, read once per process, so the
/// gallery lays them out as the shelf does: one column, the cards above the games.
@MainActor
struct PairedCards {
    let quiz: QuizModel
    let tiers: TiersModule

    static func load(_ home: HomeState) async -> PairedCards {
        let quiz = QuizModel(client: QuizDemo.client(stage: "intro"))
        quiz.send(.appeared)
        await quiz.settled()
        let model = TiersModel(client: TiersDemo.client(stage: "ranking"))
        model.send(.appeared)
        await model.settled()
        return PairedCards(quiz: quiz, tiers: TiersModule(model: model))
    }

    func section(_ home: HomeState) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            QuizCard(model: quiz, partner: nil) {}
            tiers.usCard(.home(home, session: nil, plus: nil)) {}
            UsGamesSection(state: home)
        }
    }
}

/// The Us tab's host: the app's own state, with the paired phone's cards on the shelf when given.
@MainActor
final class GalleryUsHost: UsHost {
    private let home: HomeState
    private let paired: PairedCards?

    init(home: HomeState, paired: PairedCards?) {
        self.home = home
        self.paired = paired
    }

    var viewer: String { home.viewer }
    var otherPartner: String { home.otherPartner }
    var partners: (String, String) { home.partners }
    var daysTogether: Int? { home.daysTogether }
    var togetherSince: Date? { home.togetherSince }
    var profile: CoupleStore { home.profile }
    var us: UsStore { home.us }
    var moments: MomentStore { home.moments }
    var streak: StreakStore { home.streak }
    var remoteFlags: RemoteFlags { home.remoteFlags }
    var events: EventReporter { .none }
    var usRoute: UsView.Route? {
        get { home.usRoute }
        set { home.usRoute = newValue }
    }
    var coatName: String { home.coatName }
    var coatAvatarName: String { home.coatAvatarName }

    func thumbnail(_ name: String, _ maxPixels: Int) -> UIImage? { home.thumbnail(name, maxPixels) }
    func addMoment(_ image: UIImage, caption: String, shares: Bool) -> Bool { false }
    func refreshGifts() async {}
    func visitCat() {}

    func gamesSection() -> AnyView {
        guard let paired else { return home.gamesSection() }
        return AnyView(paired.section(home))
    }

    func gameScreen(_ game: UsGame) -> AnyView { home.gameScreen(game) }
}

/// The Shop's host: the app's own state, with launch values of its own and an item preview that keeps its still,
/// in place of the 3D turntable.
@MainActor
final class GalleryShopHost: ShopHost {
    private let home: HomeState
    private let launch: [String: String]

    init(home: HomeState, launch: [String: String]) {
        self.home = home
        self.launch = launch
    }

    var shop: ShopModel { home.shop }
    var shopCategory: ShopCategory {
        get { home.shopCategory }
        set { home.shopCategory = newValue }
    }
    var shopFocus: ShopFocus? {
        get { home.shopFocus }
        set { home.shopFocus = newValue }
    }
    var petName: String { home.petName }
    var remoteFlags: RemoteFlags { home.remoteFlags }
    var coatAvatarName: String { home.coatAvatarName }
    var storeIsMock: Bool { home.storeIsMock }
    func isPlaced(_ itemID: String) -> Bool { home.isPlaced(itemID) }
    func decorate(_ item: String?) {}
    func makeItemPreview() -> any ItemPreview { StillPreview() }
    func launchValue(_ key: String) -> String? { launch[key] }
}

/// A preview whose scene never draws, so the item sheet keeps the item's still picture.
@MainActor
private final class StillPreview: ItemPreview {
    var isDrawn: Bool { false }
    var isRevealed = false
    var isDragging = false
    func spin(_ delta: Float) {}
    func celebrate() {}
    func scene(for item: FeatureShop.ShopItem) -> AnyView { AnyView(EmptyView()) }
}
