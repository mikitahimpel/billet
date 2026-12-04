import Design
import FeaturePuzzles
import FeatureQuiz
import ProfileInterface
import FeatureUs
import SwiftUI
import UsInterface

/// The Us tab's Games shelf: a poster for each game, which opens the game's sheet, under the couple quiz's card. The
/// quiz's sheet hangs here, on a view that is always drawn, so it stays open while the quiz reloads.
struct UsGamesSection: View {
    let state: HomeState

    @Environment(ServerSession.self) private var session: ServerSession?
    /// The round for a build without a server, which has no partner to play with.
    @State private var unpaired = WhoKnowsModel(sync: nil, viewer: nil, catalog: [])
    @State private var unpairedRiddles = DrawGuessModel(sync: nil, viewer: nil, words: .bundled)
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsQuiz = false

    private var whoKnows: WhoKnowsModel { session?.whoKnows ?? unpaired }
    private var drawGuess: DrawGuessModel { session?.drawGuess ?? unpairedRiddles }

    var body: some View {
        let partner = state.profile.name(of: state.otherPartner)
        VStack(alignment: .leading, spacing: Space.m) {
            if let quiz = session?.quiz(events: state.events) {
                QuizCard(model: quiz, partner: partner) { showsQuiz = true }
            }
            SectionHeader("Games")
            let posters = Group {
                let whoKnowsStatus = WhoKnowsModel.status(whoKnows.phase, remaining: whoKnows.remaining,
                                                          partner: partner)
                PosterCard("Who knows who", status: whoKnowsStatus, emphasis: whoKnows.phase == .revealed,
                           action: { state.usRoute = .whoKnows }) {
                    GamePoster(game: .whoKnows, coat: state.coatName, thumbnail: state.thumbnail)
                }
                PosterCard("Draw & guess", status: drawGuessStatus(partner: partner),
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
        .sheet(isPresented: $showsQuiz, onDismiss: { session?.quiz(events: state.events).send(.cancelTapped) }) {
            if let quiz = session?.quiz(events: state.events) {
                UsQuizSheet(state: state, model: quiz, partner: partner)
            }
        }
        .task(id: session?.isPaired) {
            session?.quiz(events: state.events).send(.appeared)
            await whoKnows.load()
            await drawGuess.load()
        }
    }

    /// Live presence on the shelf: a partner with the app open can join at once.
    private func puzzleStatus(_ idle: String) -> String {
        session?.partnerHere == true ? "\(state.profile.name(of: state.otherPartner)) is here now" : idle
    }

    private func drawGuessStatus(partner: String) -> String {
        DrawGuessModel.status(drawGuess.phase, partner: partner,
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
                         relay: session?.puzzles)
        case .shelf:
            ShelfScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                        together: session?.isPaired != true, relay: session?.puzzles)
        case .keys:
            KeysScreen(state: state, client: puzzleClient, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me,
                       together: session?.isPaired != true, relay: session?.puzzles)
        }
    }
}
