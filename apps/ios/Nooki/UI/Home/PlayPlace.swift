import BilletKit
import Design
import FeatureMischief
import FeatureShop
import FeatureStory
import FeatureUs
import Foundation
import RoomInterface
import StoryInterface
import SwiftUI
import UsInterface
import ProfileInterface
import WidgetBridge
import Wire

extension AppSettings {
    /// Labs: the pair's games live at a piece in the Living room, whatever the server says. Starts on in a Labs
    /// TestFlight build (`PlayPlace.startsOn`), off in Debug; a Release build reads only `play-place`.
    nonisolated static let gamesInRoomKey = "labs.gamesInRoom"
    /// What the place has shown: the partner's moves already seen and whether its sheet has explained itself.
    nonisolated static let playMemoryKey = "play.memory"
}

/// The switch, the server flag and the store of the piece in the Living room the pair's games live at
/// (`PlayPlaceMachine`).
enum PlayPlace {
    /// The Labs switch's value before anyone touches it.
    nonisolated static let startsOn: Bool = {
        #if LABS_YES
        true
        #else
        false
        #endif
    }()

    /// In Debug and Labs builds the Labs switch decides; in Release, the server's `play-place`.
    static func isOn(_ switched: Bool, remote: RemoteFlags) -> Bool {
        #if DEBUG || LABS_YES
        switched
        #else
        remote.variant(of: Experiments.playPlace) == "on"
        #endif
    }

    @MainActor
    static func store() -> Store<PlayPlaceMachine> {
        let memory = UserDefaults.standard.data(forKey: AppSettings.playMemoryKey)
            .flatMap { try? JSONDecoder().decode(PlayPlaceMachine.Memory.self, from: $0) }
            ?? PlayPlaceMachine.Memory()
        return Store(initial: PlayPlaceMachine.initial(memory)) { output in
            switch output {
            case .wait(let id):
                try? await Task.sleep(for: PlayPlaceMachine.firstLook)
                return .waited(id)
            case .remember(let memory):
                // `UserDefaults` is not Sendable, so the run closure reads the shared one rather than capturing it.
                UserDefaults.standard.set(try? JSONEncoder().encode(memory), forKey: AppSettings.playMemoryKey)
                return nil
            }
        }
    }
}

/// A game the place offers.
enum PlayGame: Hashable, Identifiable {
    case sudoku, shelf, keys, checkers, hideAndSeek, drawGuess, mystery

    var id: Self { self }

    var title: String {
        switch self {
        case .sudoku: "Sudoku for two"
        case .shelf: "A way up"
        case .keys: "Two keys"
        case .checkers: "Checkers"
        case .hideAndSeek: "Hide & seek"
        case .drawGuess: "Draw & guess"
        case .mystery: "The mystery"
        }
    }

    var symbol: String {
        switch self {
        case .sudoku: "square.grid.3x3.fill"
        case .shelf: "books.vertical.fill"
        case .keys: "lock.fill"
        case .checkers: "circle.grid.2x2.fill"
        case .hideAndSeek: "sparkle.magnifyingglass"
        case .drawGuess: "scribble.variable"
        case .mystery: "magnifyingglass.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .sudoku: UsTint.honey.color
        case .shelf: UsTint.sage.color
        case .keys: UsTint.sun.color
        case .checkers: UsTint.coral.color
        case .hideAndSeek: UsTint.lilac.color
        case .drawGuess: UsTint.coral.color
        case .mystery: UsTint.sky.color
        }
    }
}

/// A line's way in: one of the place's own games, or a feature module's sheet (docs/modules.md), or the locked page
/// of a Plus game whose free game is played.
enum PlayEntry: Hashable {
    case game(PlayGame)
    case module(String)
    case locked(Wire.PlayGame)

    /// The line's identifier for UI tests: `play-sudoku`, `play-tier-lists`.
    var identifier: String {
        switch self {
        case .game(let game): "play-\(game)"
        case .module(let key): "play-\(key)"
        case .locked(let game): "play-locked-\(game.rawValue)"
        }
    }
}

/// One game on the place's sheet: what it is, what is going on in it, and what the partner did there that can be
/// seen. Sudoku for two and A way up report no moves: their frames reach only a game screen that is open.
struct PlayLine: Identifiable {
    let entry: PlayEntry
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    /// What is going on now, nil when nothing is.
    let going: String?
    let news: PlayPlaceMachine.News?
    /// How the row reads from the game's Plus access: plain, "Your first game is free", or a Plus chip.
    let mark: PlayRowMark
    /// Where a tap goes: the game, or its locked page.
    let tap: PlayEntry

    var id: PlayEntry { entry }

    /// `access` is the Plus game's, `.free` for one that stays free. `active`: a game of it is under way, which a
    /// lock never stops.
    init(
        game: PlayGame, detail: String, going: String?, news: PlayPlaceMachine.News?,
        access: PlayAccess = .free, active: Bool = false
    ) {
        entry = .game(game)
        title = game.title
        symbol = game.symbol
        tint = game.tint
        self.detail = detail
        self.going = going
        self.news = news
        mark = PlayRowMark(access)
        let opens = PlayTap(access, going: active) == .open
        tap = opens ? .game(game) : game.plus.map(PlayEntry.locked) ?? .game(game)
    }

    init(module key: String, _ line: ModulePlayLine) {
        entry = .module(key)
        title = line.title
        symbol = line.symbol
        tint = line.tint
        detail = line.detail
        going = line.going
        news = line.news
        mark = .plain
        tap = .module(key)
    }

    /// The row's second line, with the free game named while it is left.
    var shownDetail: String {
        switch mark {
        case .plain, .plus: detail
        case .firstFree: "\(detail)\nYour first game is free"
        }
    }
}

/// The games this phone has, each by its own flag, in the order the sheet lists them.
@MainActor
struct PlayBoard {
    let state: HomeState
    let session: ServerSession?
    /// The Plus games' access, as the server last said; nothing is locked before it has.
    var access: PlayAccessMachine.State = .unknown

    private var partner: PartnerWords { state.partnerWords }

    private func plusAccess(of game: PlayGame) -> PlayAccess {
        game.plus.map(access.access(of:)) ?? .free
    }

    var lines: [PlayLine] {
        var lines: [PlayLine] = []
        if PuzzlesGate.isOn(remote: state.rooms.remote) {
            lines.append(puzzle(.sudoku, detail: "One board, both of you on it"))
            lines.append(puzzle(.shelf, detail: "Pack the shelf, leave \(state.petName) a way up"))
        }
        if KeysGate.isOn(remote: state.rooms.remote) {
            lines.append(puzzle(.keys, detail: "One lock, two halves of the clues"))
        }
        if CheckersGate.isOn(remote: state.rooms.remote) {
            lines.append(puzzle(.checkers, detail: "By turns, from wherever you are"))
        }
        if state.mischiefOn { lines.append(hideAndSeek) }
        lines.append(drawGuess)
        if let book = state.story.state.book { lines.append(mystery(book)) }
        lines += moduleLines
        return lines
    }

    private var moduleLines: [PlayLine] {
        guard let session else { return [] }
        let context = ModuleContext.home(state, session: session, plus: nil)
        return session.modules(events: state.events).compactMap { module in
            module.playLine(context).map { PlayLine(module: module.key, $0) }
        }
    }

    var news: [PlayPlaceMachine.News] { lines.compactMap(\.news) }

    /// A puzzle always opens: its screen shows the round under way, and its own start asks the gate.
    private func puzzle(_ game: PlayGame, detail: String) -> PlayLine {
        let here = session?.partnerHere == true ? "\(partner.sentenceStart) is here now" : nil
        return PlayLine(game: game, detail: detail, going: here, news: nil, access: plusAccess(of: game), active: true)
    }

    private var hideAndSeek: PlayLine {
        let model = state.mischief
        let detail = "Hide the toy mouse, or look for \(partner.possessive)"
        let hideAccess = plusAccess(of: .hideAndSeek)
        if let theirs = model.theirs {
            let line = "\(partner.sentenceStart) hid the mouse for you"
            return PlayLine(game: .hideAndSeek, detail: detail, going: line,
                            news: .init(key: "mischief.\(theirs.id)", line: line), access: hideAccess, active: true)
        }
        let going = model.mine == nil ? nil : "Your mouse is still hidden"
        return PlayLine(game: .hideAndSeek, detail: detail, going: going, news: nil, access: hideAccess,
                        active: model.mine != nil)
    }

    private var drawGuess: PlayLine {
        guard let model = session?.drawGuess else {
            return PlayLine(game: .drawGuess, detail: "Draw a word, guess a word", going: nil, news: nil)
        }
        let status = DrawGuessModel.status(
            model.phase, partner: partner, letters: model.theirs?.shape.reduce(0, +) ?? 0,
            lastEnded: model.lastEnded, endedMine: model.lastEnded.map(model.isMine) ?? false)
        switch model.phase {
        case .guess:
            let news = model.theirs.map { PlayPlaceMachine.News(key: "riddle.\($0.id.rawValue)", line: status) }
            return PlayLine(game: .drawGuess, detail: "Draw a word, guess a word", going: status, news: news)
        case .waiting:
            return PlayLine(game: .drawGuess, detail: "Draw a word, guess a word", going: status, news: nil)
        case .loading, .draw, .ended, .unpaired, .offline:
            return PlayLine(game: .drawGuess, detail: status, going: nil, news: nil)
        }
    }

    private func mystery(_ book: CaseMachine.Book) -> PlayLine {
        let detail = "One case, a clue a day, each of you holds half"
        let latest = book.partner.max { $0.at < $1.at }
        let news = latest.map { mark in
            PlayPlaceMachine.News(key: "story.\(mark.episode).\(mark.ref)", line: Self.line(for: mark, partner: partner))
        }
        let season = book.season
        let going = season.focus.flatMap { focus in
            season.chapter == .playing(focus) ? Self.going(season.cases[focus], partner: partner) : nil
        }
        let active = season.focus.map { season.chapter == .playing($0) } ?? false
        return PlayLine(game: .mystery, detail: detail, going: going, news: news, access: plusAccess(of: .mystery),
                        active: active)
    }

    private static func line(for mark: CaseMark, partner: PartnerWords) -> String {
        switch mark.kind {
        case .found: mark.ref == Episode.endingRef ? "\(partner.sentenceStart) watched the ending" : "\(partner.sentenceStart) found a clue"
        case .named: "\(partner.sentenceStart) named a suspect"
        }
    }

    private static func going(_ progress: CaseProgress, partner: PartnerWords) -> String? {
        switch progress.stage {
        case .clues(let next):
            guard progress.beats.indices.contains(next) else { return nil }
            switch progress.beats[next] {
            case .waiting(partnerLooked: true): return "\(partner.sentenceStart) has their half of a clue"
            case .waiting(partnerLooked: false): return "A clue is waiting"
            case .looked(partnerLooked: false): return "Waiting for \(partner.possessive) half"
            case .looked(partnerLooked: true), .compared, .notYet: return nil
            }
        case .naming: return "Time to name a suspect"
        case .named: return "Waiting for \(partner.subject) to name a suspect"
        case .readyToTell: return "The ending is ready"
        case .told: return nil
        }
    }
}

/// The place's sheet was asked for: what was new when it opened, which the sheet raises, and whether it explains
/// itself this time.
struct PlayOpening: Identifiable {
    let id = UUID()
    let fresh: Set<String>
    let explains: Bool
}

/// What is going on in the pair's games, then the games to start. A game opens through its own way in, once this
/// sheet is down.
struct PlayTogetherSheet: View {
    let lines: [PlayLine]
    let opening: PlayOpening
    let partner: PartnerWords
    let start: (PlayEntry) -> Void

    private var going: [PlayLine] { lines.filter { $0.going != nil } }

    var body: some View {
        BilletSheet("Play together", size: .fit) {
            VStack(alignment: .leading, spacing: Space.section) {
                if opening.explains {
                    Text("Your games for two live here. When \(partner.subject) makes a move, this dresser glows "
                        + "softly until you look.")
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if going.isEmpty {
                    Text("Nothing is waiting for you right now.")
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.textSecondary)
                } else {
                    GroupedSection(header: "Going on", inset: StatusRow.inset) {
                        ForEach(going) { line in
                            StatusRow(line.title, state: line.going ?? "", symbol: line.symbol,
                                      tint: line.tint, emphasis: isNew(line) ? .raised : .quiet,
                                      action: "Open") { start(line.tap) }
                        }
                    }
                }
                GroupedSection(header: "Games") {
                    ForEach(lines) { line in
                        Button { start(line.tap) } label: {
                            Row(line.title, detail: line.shownDetail, symbol: line.symbol, tint: line.tint) {
                                switch line.mark {
                                case .plain, .firstFree: RowChevron()
                                case .plus: Chip("Plus")
                                }
                            }
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier(line.entry.identifier)
                    }
                }
            }
        }
        .accessibilityIdentifier("playSheet")
    }

    private func isNew(_ line: PlayLine) -> Bool {
        line.news.map { opening.fresh.contains($0.key) } ?? false
    }
}

/// The place's sheet and the game it starts, presented over Home. Each game opens as it does elsewhere: the puzzles
/// and Draw & guess as their Us screens, Hide & seek as its sheet, the mystery as its case file.
struct PlayPresenting: ViewModifier {
    let state: HomeState
    let store: Store<PlayPlaceMachine>
    @Binding var opening: PlayOpening?

    @Environment(ServerSession.self) private var session: ServerSession?
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var chosen: PlayEntry?
    @State private var screen: PlayScreen?
    @State private var hideAndSeek = false
    @State private var locked: LockedPlay?
    @State private var openModule: OpenModule?
    /// The module whose sheet is up, kept past the sheet item so it hears that its sheet went down.
    @State private var shownModule: String?

    private struct PlayScreen: Identifiable {
        let game: UsGame
        var id: String { "\(game)" }
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: $opening, onDismiss: closed) { opening in
                PlayTogetherSheet(
                    lines: PlayBoard(state: state, session: session, access: access).lines, opening: opening,
                    partner: state.partnerWords
                ) { game in
                    chosen = game
                    self.opening = nil
                }
            }
            .sheet(item: $screen) { screen in UsGameScreen(state: state, game: screen.game) }
            .task {
                #if DEBUG
                // `-playGame checkers` (or keys, shelf, sudoku, whoKnows, drawGuess) opens that game's sheet, for
                // screenshots without tapping through a room that never holds still.
                if let game = UserDefaults.standard.string(forKey: "playGame").flatMap(Self.launchGame) {
                    try? await Task.sleep(for: .seconds(2))
                    screen = PlayScreen(game: game)
                }
                #endif
            }
            .sheet(isPresented: $hideAndSeek) { MischiefSheet(state: state) }
            .playLockedPage($locked, state: state)
            .sheet(item: $openModule, onDismiss: moduleClosed) { open in
                if let module = module(open.key) {
                    module.sheet(.home(state, session: session, plus: plus))
                }
            }
    }

    private var access: PlayAccessMachine.State { session?.playAccess.state ?? .unknown }

    private static func launchGame(_ name: String) -> UsGame? {
        switch name {
        case "whoKnows": .whoKnows
        case "drawGuess": .drawGuess
        case "sudoku": .sudoku
        case "shelf": .shelf
        case "keys": .keys
        case "checkers": .checkers
        default: nil
        }
    }

    private func moduleClosed() {
        module(shownModule)?.closed()
        shownModule = nil
    }

    private func module(_ key: String?) -> (any AppModule)? {
        session?.modules(events: state.events).first { $0.key == key }
    }

    /// A sheet cannot present over the one that is leaving, so the game opens once this one is down.
    private func closed() {
        store.send(.closed)
        guard let entry = chosen else { return }
        chosen = nil
        let game: PlayGame
        switch entry {
        case .module(let key):
            module(key)?.opened()
            shownModule = key
            openModule = OpenModule(key: key)
            return
        case .locked(let lockedGame):
            locked = LockedPlay(game: lockedGame)
            return
        case .game(let chosenGame):
            game = chosenGame
        }
        switch game {
        case .sudoku: screen = PlayScreen(game: .sudoku)
        case .shelf: screen = PlayScreen(game: .shelf)
        case .keys: screen = PlayScreen(game: .keys)
        case .checkers: screen = PlayScreen(game: .checkers)
        case .drawGuess: screen = PlayScreen(game: .drawGuess)
        case .hideAndSeek: hideAndSeek = true
        case .mystery: state.story.send(.opened)
        }
    }
}

/// Tells the place's store what the games report the partner did, while the place is on. Only this modifier reads
/// the games' models, so their changes never re-evaluate Home's body.
struct PlayNewsFeed: ViewModifier {
    let state: HomeState
    let store: Store<PlayPlaceMachine>
    let on: Bool

    @Environment(ServerSession.self) private var session: ServerSession?

    func body(content: Content) -> some View {
        let news = reported
        content
            .onChange(of: news, initial: true) { _, news in store.send(.news(news)) }
            // Draw & guess reads its round when its screen is opened; Home asks too, so a riddle can be told here.
            .task(id: on && session?.isPaired == true) {
                guard on, let model = session?.drawGuess else { return }
                await model.load()
            }
    }

    private var reported: [PlayPlaceMachine.News] {
        guard on else { return [] }
        var news = PlayBoard(state: state, session: session).news
        #if DEBUG
        // `-playNews "<line>"` adds one move by the partner, to look at the place without a partner playing.
        if let line = UserDefaults.standard.string(forKey: "playNews") {
            news.append(PlayPlaceMachine.News(key: "seeded.\(line)", line: line))
        }
        #endif
        return news
    }
}
