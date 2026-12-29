import Design
import FeaturePuzzles
import FeatureQuiz
import FeatureRecap
import FeatureShop
import ProfileInterface
import FeatureUs
import SwiftUI
import UsInterface

/// The Us tab's Games shelf: a poster for each game, which opens the game's sheet, under the weekly recap's and the
/// couple quiz's cards and the feature modules' cards. Their sheets hang here, on a view that is always drawn, so they
/// stay open while a card reloads.
struct UsGamesSection: View {
    let state: HomeState

    @Environment(ServerSession.self) private var session: ServerSession?
    /// The round for a build without a server, which has no partner to play with.
    @State private var unpaired = WhoKnowsModel(sync: nil, viewer: nil, catalog: [])
    @State private var unpairedRiddles = DrawGuessModel(sync: nil, viewer: nil, words: .bundled)
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var showsQuiz = false
    @State private var showsRecap = false
    @State private var openModule: OpenModule?
    /// The module whose sheet is up, kept past the sheet item so it hears that its sheet went down.
    @State private var shownModule: String?

    private var modules: [any AppModule] {
        #if DEBUG
        if UsDemo.isOn { return UsDemo.modules }
        #endif
        return session?.modules(events: state.events) ?? []
    }

    private var quiz: QuizModel? {
        #if DEBUG
        if UsDemo.isOn { return UsDemo.quiz }
        #endif
        return session?.quiz(events: state.events)
    }

    private var recap: RecapModel? {
        #if DEBUG
        if UsDemo.isOn { return UsDemo.recap }
        #endif
        return session?.recap(events: state.events)
    }
    private var moduleContext: ModuleContext { .home(state, session: session, plus: plus) }

    /// The partner's name only when this phone has it, for copy that says "your partner" otherwise.
    private var knownPartner: String? { state.profile.couple.knownName(of: state.otherPartner) }

    private var whoKnows: WhoKnowsModel { session?.whoKnows ?? unpaired }
    private var drawGuess: DrawGuessModel { session?.drawGuess ?? unpairedRiddles }

    var body: some View {
        // The modules' cards are one section and the games' shelf another, a section's gap apart.
        VStack(alignment: .leading, spacing: Space.section) {
            if recap != nil || quiz != nil || !modules.isEmpty {
                VStack(alignment: .leading, spacing: Space.item) {
                    if let recap {
                        RecapCard(model: recap, cat: state.petName) { showsRecap = true }
                    }
                    if let quiz {
                        QuizCard(model: quiz, partner: knownPartner) { showsQuiz = true }
                    }
                    ForEach(modules, id: \.key) { module in
                        module.usCard(moduleContext) {
                            module.opened()
                            shownModule = module.key
                            openModule = OpenModule(key: module.key)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: Space.item) {
                SectionHeader("Games", symbol: "gamecontroller.fill", tint: UsTint.lilac.color)
                shelf
            }
        }
        .sheet(isPresented: $showsQuiz, onDismiss: { quiz?.send(.cancelTapped) }) {
            if let quiz {
                UsQuizSheet(state: state, model: quiz, partner: knownPartner)
            }
        }
        .sheet(isPresented: $showsRecap) {
            if let recap {
                UsRecapSheet(state: state, model: recap)
            }
        }
        .sheet(item: $openModule, onDismiss: moduleClosed) { open in
            if let module = modules.first(where: { $0.key == open.key }) {
                module.sheet(moduleContext)
            }
        }
        .task(id: session?.isPaired) {
            quiz?.send(.appeared)
            recap?.send(.appeared)
            for module in modules { module.appeared() }
            await whoKnows.load()
            await drawGuess.load()
        }
    }

    /// The games as posters on a shelf that scrolls sideways; stacked at the accessibility sizes.
    @ViewBuilder private var shelf: some View {
        let posters = Group {
            let whoKnowsStatus = WhoKnowsModel.status(whoKnows.phase, remaining: whoKnows.remaining,
                                                      partner: state.partnerWords)
            PosterCard("Who knows who", status: whoKnowsStatus, emphasis: whoKnows.phase == .revealed,
                       action: { state.usRoute = .whoKnows }) {
                GamePoster(game: .whoKnows, coat: state.coatName, thumbnail: state.thumbnail)
            }
            PosterCard("Draw & guess", status: drawGuessStatus,
                       emphasis: drawGuess.phase == .guess, action: { state.usRoute = .drawGuess }) {
                GamePoster(game: .drawGuess, coat: state.coatName, thumbnail: state.thumbnail)
            }
            if PuzzlesGate.isOn(remote: state.rooms.remote) {
                PosterCard("Sudoku for two", status: puzzleStatus("One board, both of you on it"),
                           action: { state.usRoute = .sudoku }) {
                    GamePoster(game: .sudoku, coat: state.coatName, thumbnail: state.thumbnail)
                }
                .accessibilityIdentifier("usSudoku")
                PosterCard("A way up", status: puzzleStatus("Pack the shelf, leave \(CatProfile.name()) a way up"),
                           action: { state.usRoute = .shelf }) {
                    GamePoster(game: .shelf, coat: state.coatName, thumbnail: state.thumbnail)
                }
                .accessibilityIdentifier("usShelf")
            }
            if KeysGate.isOn(remote: state.rooms.remote) {
                PosterCard("Two keys", status: puzzleStatus("One lock, two halves of the clues"),
                           action: { state.usRoute = .keys }) {
                    GamePoster(game: .keys, coat: state.coatName, thumbnail: state.thumbnail)
                }
                .accessibilityIdentifier("usKeys")
            }
            if CheckersGate.isOn(remote: state.rooms.remote) {
                PosterCard("Checkers", status: puzzleStatus("By turns, from wherever you are"),
                           action: { state.usRoute = .checkers }) {
                    GamePoster(game: .checkers, coat: state.coatName, thumbnail: state.thumbnail)
                }
                .accessibilityIdentifier("usCheckers")
            }
            if state.kitchenOn {
                PosterCard("Kitchen", status: kitchenStatus, emphasis: !state.kitchen.waiting.isEmpty,
                           action: { state.kitchenOpen = true }) {
                    GamePoster(game: .kitchen, coat: state.coatName, thumbnail: state.thumbnail)
                }
                .accessibilityIdentifier("usKitchen")
            }
        }
        if typeSize.isAccessibilitySize {
            VStack(spacing: Space.m) { posters }
        } else {
            // Three fifths of the width each, so the next poster peeks in from the edge.
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Space.m) {
                    posters.containerRelativeFrame(.horizontal, count: 5, span: 3, spacing: Space.m)
                }
                // Each poster as tall as its art and words, not the height the scroll view offers.
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func moduleClosed() {
        modules.first { $0.key == shownModule }?.closed()
        shownModule = nil
    }

    /// Live presence on the shelf: a partner with the app open can join at once.
    private func puzzleStatus(_ idle: String) -> String {
        session?.partnerHere == true ? "\(state.partnerWords.sentenceStart) is here now" : idle
    }

    /// A dish waiting under the cloche, or what the kitchen is for.
    private var kitchenStatus: String {
        let waiting = state.kitchen.waiting.count
        guard waiting > 0 else { return "Cook something for each other" }
        let who = state.partnerWords.sentenceStart
        return waiting == 1 ? "\(who) cooked you something" : "\(who) cooked you \(waiting) dishes"
    }

    private var drawGuessStatus: String {
        DrawGuessModel.status(drawGuess.phase, partner: state.partnerWords,
                              letters: drawGuess.theirs?.shape.reduce(0, +) ?? 0, lastEnded: drawGuess.lastEnded,
                              endedMine: drawGuess.lastEnded.map(drawGuess.isMine) ?? false)
    }
}

/// A game's sheet over the Us tab.
struct UsGameScreen: View {
    private var puzzleClient: PuzzleClient { session?.puzzleClient() ?? .local(LocalPuzzles.shared) }

    let state: HomeState
    let game: UsGame

    @Environment(ServerSession.self) private var session: ServerSession?
    @State private var unpaired = WhoKnowsModel(sync: nil, viewer: nil, catalog: [])
    @State private var unpairedRiddles = DrawGuessModel(sync: nil, viewer: nil, words: .bundled)

    var body: some View {
        switch game {
        case .whoKnows: WhoKnowsScreen(state: state, model: session?.whoKnows ?? unpaired)
        case .drawGuess: DrawGuessScreen(state: state, model: session?.drawGuess ?? unpairedRiddles)
        case .sudoku:
            SudokuScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                         alone: session?.isPaired != true, relay: session?.puzzles)
        case .shelf:
            ShelfScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                        together: session?.isPaired != true, relay: session?.puzzles)
        case .keys:
            KeysScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                       together: session?.isPaired != true, relay: session?.puzzles)
        case .checkers:
            CheckersScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                           together: session?.isPaired != true, relay: session?.puzzles)
        }
    }
}
