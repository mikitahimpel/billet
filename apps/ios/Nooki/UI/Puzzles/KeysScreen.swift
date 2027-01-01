import Design
import FeaturePuzzles
import ProfileInterface
import PuzzlesInterface
import SwiftUI

/// Two keys, as a sheet over the Us tab: one lock, each partner holding half of its clues. Either turns any
/// dial; the lock opens when every clue of both is true.
struct KeysScreen: View {
    let state: HomeState
    let me: String
    /// Both halves on this phone: there is no partner to hold the other.
    let together: Bool
    let relay: PuzzleRelay?

    @State private var store: KeysStore
    @State private var feel: PuzzleFeel<KeysMachine.Feel>
    @State private var level = KeysLevel.gentle
    @Environment(\.playGate) private var playGate
    @State private var locked: LockedPlay?

    init(state: HomeState, client: PuzzleClient, me: String, together: Bool, relay: PuzzleRelay?) {
        self.state = state
        self.me = me
        self.together = together
        self.relay = relay
        let feel = PuzzleFeel<KeysMachine.Feel>()
        _feel = State(initialValue: feel)
        _store = State(initialValue: .keys(client, feel: feel))
    }

    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        BilletSheet("Two keys", subtitle: subtitle) {
            content
        } primary: {
            primary
        } secondary: {
            EmptyView()
        }
        .haptic(trigger: feel.count) { _, _ in feel.last.map(Self.haptic) }
        .haptic(.selection, trigger: level)
        .playLockedPage($locked, state: state)
        .task { open() }
        .onDisappear {
            store.send(.left)
            relay?.clear()
        }
    }

    private static func haptic(_ felt: KeysMachine.Feel) -> Haptic {
        switch felt {
        case .turned: .selection
        case .opened: .success
        }
    }

    @ViewBuilder private var primary: some View {
        switch store.state {
        case .intro(let intro):
            PrimaryButton("Play", symbol: "play.fill") {
                guard playGate.allowsNew(.keys) else {
                    locked = LockedPlay(game: .keys)
                    return
                }
                store.send(.began(seed: UInt64.random(in: .min ... .max), level: level))
            }
            .accessibilityIdentifier("keysBegin")
        case .open:
            PrimaryButton("New lock") { store.send(.again) }
                .accessibilityIdentifier("keysAgain")
        case .closed, .loading, .playing:
            EmptyView()
        }
    }

    private func open() {
        relay?.moved = { [store] game, round, move in
            if game == .keys { store.send(.relayed(round: round, move)) }
        }
        relay?.cursor = { [store] game, round, cursor in
            if game == .keys { store.send(.cursor(round: round, cursor)) }
        }
        relay?.partnerAway = { [store] in store.send(.partnerLeft) }
        relay?.online = { [store] in store.send(.online) }
        store.send(.opened(KeysMachine.Seat(me: me, salt: puzzleSalt(), together: together)))
    }

    private var subtitle: String? {
        switch store.state {
        case .playing(let play), .open(let play): play.partnerIsHere ? "\(partner.sentenceStart) is here" : nil
        case .closed, .loading, .intro: nil
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .closed, .loading:
            LoadingState("Opening the lock")
        case .intro(let intro):
            introduce(intro)
        case .playing(let play):
            playing(play)
        case .open(let play):
            opened(play)
        }
    }

    // MARK: Intro

    /// The same intro as Sudoku's and Checkers': the game's poster, one line, the lock's level.
    private func introduce(_ intro: KeysMachine.Intro) -> some View {
        GameIntro(together
            ? "One lock, two halves of its clues. Pass the phone: here you hold both."
            : "One lock, two halves of its clues. Tell each other what yours say; it opens when every clue is true.") {
            GameIntroPoster(state: state, game: .keys)
        } detail: {
            VStack(spacing: Space.s) {
                HStack(spacing: Space.s) {
                    ForEach(KeysLevel.allCases, id: \.self) { choice in
                        FilterChip(choice.title, symbol: choice.symbol, isSelected: level == choice) { level = choice }
                            .accessibilityIdentifier("keysLevel-\(choice.rawValue)")
                    }
                }
                if intro.offline {
                    Text("The room is out of reach. A lock started now stays here until it's back.")
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            // Three chips share one row; past xxLarge they would be cut.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    // MARK: Playing

    private func playing(_ play: KeysMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.section) {
            dials(play.board, enabled: true)
            clues(play)
            if let theirs = play.theirs {
                Text("\(partner.sentenceStartPossessive) clues: \(play.board.happy(theirs)) of \(play.lock.clues(theirs).count) happy")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
                    .accessibilityIdentifier("keysPartnerCount")
            }
            if play.sync.unsent {
                Text("Saved on this phone. It goes over to \(partner.subject) once you're online.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    /// The lock's dials as game pieces, as big as a row of them fits; five on an SE take the smaller size.
    private func dials(_ board: KeysBoard, enabled: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            dialRow(board, enabled: enabled, diameter: Size.dial)
            dialRow(board, enabled: enabled, diameter: Size.control)
        }
        // Five round dials share one row; past xxLarge they would not fit an SE.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func dialRow(_ board: KeysBoard, enabled: Bool, diameter: CGFloat) -> some View {
        HStack(spacing: Space.m) {
            ForEach(board.dials.indices, id: \.self) { dial in
                VStack(spacing: Space.xs) {
                    RoundButton(symbol: board.dials[dial].map(Self.picture) ?? "circle.dotted",
                                label: Self.dialLabel(dial, board.dials[dial]),
                                style: board.dials[dial] == nil ? .quiet : .honey,
                                diameter: diameter) {
                        store.send(.turned(dial))
                    }
                    .disabled(!enabled)
                    .contextMenu {
                        if enabled, board.dials[dial] != nil {
                            Button("Blank", systemImage: "circle.dotted") { store.send(.cleared(dial)) }
                        }
                    }
                    .accessibilityIdentifier("keysDial\(dial)")
                    Text("\(dial + 1)")
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.textSecondary)
                }
            }
        }
        .fixedSize()
        // Each choice centres itself: `ViewThatFits` takes the whole width and sets its child at the leading edge.
        .frame(maxWidth: .infinity)
    }

    /// The clues on one card, each ticked as the dials make it true.
    private func clues(_ play: KeysMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(play.half == nil ? "The clues" : "Your clues")
            Card {
                VStack(alignment: .leading, spacing: Space.m) {
                    ForEach(Array(play.clues.enumerated()), id: \.offset) { _, clue in
                        let holds = play.board.holds(clue)
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Image(systemName: holds ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(holds ? Ink.accentText : Ink.textTertiary)
                                .accessibilityHidden(true)
                            Text(clue.sentence)
                                .foregroundStyle(holds ? Ink.textSecondary : Ink.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.ourioBody)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(holds ? "True" : "Not yet")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Open

    private func opened(_ play: KeysMachine.Play) -> some View {
        let turns = play.sync.log.moves.filter { $0.kind == .set }.count
        return VStack(alignment: .leading, spacing: Space.l) {
            dials(play.board, enabled: false)
            Text("Open! You two did it in \(turns) turns of a dial.")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Words and pictures

    private static func picture(_ symbol: Int) -> String {
        switch KeySymbol(rawValue: symbol) {
        case .moon: "moon.fill"
        case .leaf: "leaf.fill"
        case .star: "star.fill"
        case .key: "key.fill"
        case .drop: "drop.fill"
        case .heart: "heart.fill"
        case nil: "circle.dotted"
        }
    }

    private static func dialLabel(_ dial: Int, _ symbol: Int?) -> String {
        let shows = symbol.flatMap(KeySymbol.init(rawValue:))?.name ?? "blank"
        return "Dial \(dial + 1): \(shows)"
    }
}

private extension KeysLevel {
    var title: String {
        switch self {
        case .gentle: "Gentle"
        case .steady: "Steady"
        case .tricky: "Tricky"
        }
    }

    /// The same marks as Sudoku's boards: how hard, never a padlock, which reads as locked or paid.
    var symbol: String {
        switch self {
        case .gentle: "leaf.fill"
        case .steady: "cup.and.saucer.fill"
        case .tricky: "moon.stars.fill"
        }
    }
}
