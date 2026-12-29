import Design
import FeaturePuzzles
import ProfileInterface
import PuzzlesInterface
import SwiftUI

/// Sudoku for two, as a sheet over the Us tab: one board in the pair's room that either can play
/// alone, and both together when both have it open.
struct SudokuScreen: View {
    let state: HomeState
    let me: String
    /// No partner to share the board with: nothing is said to be done together.
    let alone: Bool
    let relay: PuzzleRelay?

    @State private var store: SudokuStore
    @State private var feel: PuzzleFeel<SudokuMachine.Feel>
    @State private var asksForNew = false
    @Environment(\.playGate) private var playGate
    @State private var locked: LockedPlay?

    init(state: HomeState, client: PuzzleClient, me: String, alone: Bool, relay: PuzzleRelay?) {
        self.state = state
        self.me = me
        self.alone = alone
        self.relay = relay
        let feel = PuzzleFeel<SudokuMachine.Feel>()
        _feel = State(initialValue: feel)
        _store = State(initialValue: .sudoku(client, feel: feel))
    }

    private var cat: String { CatProfile.name() }
    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        BilletSheet("Sudoku for two", subtitle: subtitle) {
            content
                .sheetMenu(isVisible: isPlaying) {
                    Button("New board", systemImage: "arrow.clockwise", role: .destructive) { asksForNew = true }
                        .accessibilityIdentifier("sudokuNew")
                }
                .destructiveConfirmation(
                    "Start a new board?",
                    message: "The board you're on goes for both of you, \(partner.possessive) digits too.",
                    action: "Start new board", isPresented: $asksForNew
                ) {
                    store.send(.newPuzzle)
                }
        } primary: {
            if case .solved = store.state {
                PrimaryButton("Another board", symbol: "sparkles") { store.send(.newPuzzle) }
                    .accessibilityIdentifier("sudokuAnother")
            }
        } secondary: {
            EmptyView()
        }
        .haptic(trigger: feel.count) { _, _ in feel.last.map(Self.haptic) }
        .haptic(trigger: store.state) { old, new in Self.haptic(from: old, to: new) }
        .playLockedPage($locked, state: state)
        .task { open() }
        .onDisappear {
            store.send(.left)
            relay?.clear()
        }
    }

    private var isPlaying: Bool {
        if case .playing = store.state { true } else { false }
    }

    private static func haptic(_ felt: SudokuMachine.Feel) -> Haptic {
        switch felt {
        case .tap: .confirm
        case .finished: .selection
        case .solved: .success
        }
    }

    /// A cell picked is a selection; a digit that clashes with its row, column or box is a miss.
    private static func haptic(from old: SudokuMachine.State, to new: SudokuMachine.State) -> Haptic? {
        guard case .playing(let before) = old, case .playing(let after) = new else { return nil }
        if after.cat == .puzzled, before.cat != .puzzled { return .wrong }
        if after.selected != before.selected, after.selected != nil { return .selection }
        return nil
    }

    private func open() {
        relay?.moved = { [store] game, round, move in
            if game == .sudoku { store.send(.relayed(round: round, move)) }
        }
        relay?.cursor = { [store] game, round, cursor in
            if game == .sudoku { store.send(.cursor(round: round, cursor)) }
        }
        relay?.partnerAway = { [store] in store.send(.partnerLeft) }
        relay?.online = { [store] in store.send(.online) }
        store.send(.opened(SudokuMachine.Seat(me: me, salt: puzzleSalt())))
    }

    private var subtitle: String? {
        switch store.state {
        case .playing(let play), .solved(let play):
            play.partnerIsHere ? "\(partner.sentenceStart) is here" : play.puzzle.level.title
        case .closed, .loading, .choosing, .making: nil
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .closed, .loading:
            LoadingState("Opening the board")
        case .making:
            LoadingState("Laying out a fresh board…")
        case .choosing(let choosing):
            choose(choosing)
        case .playing(let play):
            playing(play)
        case .solved(let play):
            solved(play)
        }
    }

    // MARK: Choosing

    private func choose(_ choosing: SudokuMachine.Choosing) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            CatLine(state: state, line: choosing.last == nil
                ? "One board for the two of you. Either can play it any time; when you're both on, you'll see "
                    + "where the other is."
                : "\(solved) \(cat) has curled up on the finished board.", keepsRoom: false)
            GroupedSection(header: "Pick a board", footer: choosing.offline
                ? "The room is out of reach right now. A board started here goes over to \(partner.subject) once it's back."
                : "Nothing is timed, and the board waits for you both.") {
                ForEach(SudokuLevel.allCases, id: \.self) { level in
                    Button {
                        guard playGate.allowsNew(.sudoku) else {
                            locked = LockedPlay(game: .sudoku)
                            return
                        }
                        store.send(.chose(level, seed: UInt64.random(in: .min ... .max)))
                    } label: {
                        Row(level.title, detail: level.blurb, symbol: level.symbol, tint: level.tint) {
                            RowChevron()
                        }
                    }
                    .buttonStyle(RowButtonStyle())
                    .accessibilityIdentifier("sudokuLevel-\(level.rawValue)")
                }
            }
        }
    }

    // MARK: Playing

    private func playing(_ play: SudokuMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: line(play))
            SudokuBoardCanvas(play: play) { store.send(.tapped($0)) }
                .accessibilityIdentifier("sudokuBoard")
            Legend(partner: alone ? nil : partner, partnerHere: play.partnerIsHere)
            keypad(play)
            HStack(spacing: Space.s) {
                Button {
                    store.send(.pencilToggled)
                } label: {
                    Label("Pencil", systemImage: "pencil")
                }
                .buttonStyle(ToggleButtonStyle(isOn: play.pencil))
                .accessibilityIdentifier("sudokuPencil")
                Button {
                    store.send(.erased)
                } label: {
                    Label("Erase", systemImage: "eraser")
                }
                .buttonStyle(ToggleButtonStyle(isOn: false))
                .accessibilityIdentifier("sudokuErase")
                Button {
                    store.send(.askedCat)
                } label: {
                    Label("Ask", systemImage: "pawprint.fill")
                }
                .buttonStyle(ToggleButtonStyle(isOn: false))
                .accessibilityLabel("Ask \(cat) to check")
                .accessibilityIdentifier("sudokuAsk")
            }
            .labelStyle(.titleAndIcon)
            // Three labels share one row; past xxLarge they would be cut.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if play.sync.unsent {
                Text("Saved on this phone. It goes over to \(partner.subject) once you're online.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    /// Nine keys in one row, as wide as the board so each stays a thumb's width on an SE. In pencil
    /// mode a digit already marked in the cell shows in honey.
    private func keypad(_ play: SudokuMachine.Play) -> some View {
        let marks = play.selected.flatMap { play.board.marks[$0] } ?? []
        return HStack(spacing: Space.xs) {
            ForEach(1...9, id: \.self) { digit in
                let done = play.board.count(of: digit) >= 9
                let marked = play.pencil && marks.contains(digit)
                Button {
                    store.send(.digit(digit))
                } label: {
                    Text("\(digit)")
                        .font(.ourioValue)
                        .monospacedDigit()
                        .foregroundStyle(done ? Ink.disabledText : marked ? Ink.accentText : Ink.text)
                        .frame(maxWidth: .infinity, minHeight: Size.control)
                        .wellSurface()
                        .contentShape(.rect)
                }
                .buttonStyle(PressScaleStyle())
                .disabled(done && !play.pencil)
                .accessibilityLabel(play.pencil ? "Pencil \(digit)" : "\(digit)")
                .accessibilityAddTraits(marked ? .isSelected : [])
                .accessibilityIdentifier("sudokuDigit\(digit)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func line(_ play: SudokuMachine.Play) -> String {
        switch play.cat {
        case .watching:
            play.selected == nil
                ? "Tap a cell, then a digit. Pencil keeps a note of what might go there."
                : "\(cat) is watching the board with you."
        case .purring: "\(cat) purrs: that one's complete."
        case .puzzled: "\(cat) tilts an ear: that digit is in its row, column or box already."
        case .sniffed(let wrong):
            wrong == 0
                ? "\(cat) sniffs every digit. All good so far."
                : "\(cat) sniffs the board and puts a paw on \(wrong) digit\(wrong == 1 ? "" : "s") that "
                    + "\(wrong == 1 ? "isn't" : "aren't") right yet."
        case .greeting: "\(partner.sentenceStart) just opened the board. \(cat) looks up."
        case .proud: solved
        }
    }

    // MARK: Solved

    private var solved: String { alone ? "Solved." : "Solved together." }

    private func solved(_ play: SudokuMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: "\(solved) \(cat) curls up on the finished board.")
            SudokuBoardCanvas(play: play) { _ in }
            Legend(partner: alone ? nil : partner, partnerHere: play.partnerIsHere)
        }
    }
}

/// Whose wash is whose, under the board.
private struct Legend: View {
    /// Nil on a phone without a partner, which has only its own digits.
    let partner: PartnerWords?
    let partnerHere: Bool

    var body: some View {
        HStack(spacing: Space.m) {
            swatch(SudokuBoardCanvas.mine, "Yours")
            if let partner {
                swatch(
                    SudokuBoardCanvas.theirs,
                    partnerHere ? "\(partner.sentenceStart), here now" : partner.sentenceStartPossessive)
            }
            Spacer(minLength: 0)
        }
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func swatch(_ tint: Color, _ title: String) -> some View {
        Label {
            Text(title)
                .font(.ourioCaption)
        } icon: {
            Image(systemName: "circle.fill")
                .foregroundStyle(tint)
        }
    }
}


extension SudokuLevel {
    var title: String {
        switch self {
        case .gentle: "Gentle"
        case .steady: "Steady"
        case .tricky: "Tricky"
        }
    }

    var blurb: String {
        switch self {
        case .gentle: "Every step is one obvious digit"
        case .steady: "Some digits have only one place left"
        case .tricky: "Pencil marks and a chat help"
        }
    }

    var symbol: String {
        switch self {
        case .gentle: "leaf.fill"
        case .steady: "cup.and.saucer.fill"
        case .tricky: "moon.stars.fill"
        }
    }

    var tint: Color {
        switch self {
        case .gentle: Color.sage
        case .steady: Color.honey
        case .tricky: Color.lilac
        }
    }
}
