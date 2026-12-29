import Design
import FeaturePuzzles
import ProfileInterface
import PuzzlesInterface
import SwiftUI

/// Checkers, as a sheet over the Us tab: one game in the pair's room, played by turns from each
/// phone. The partner is told when it is their move; nothing waits on a clock.
struct CheckersScreen: View {
    let state: HomeState
    let me: String
    /// Both sides on this phone: there is no partner to play the other.
    let together: Bool
    let relay: PuzzleRelay?

    @State private var store: CheckersStore
    @State private var feel: PuzzleFeel<CheckersMachine.Feel>
    @State private var asksForNew = false
    @Environment(\.playGate) private var playGate
    @State private var locked: LockedPlay?

    init(state: HomeState, client: PuzzleClient, me: String, together: Bool, relay: PuzzleRelay?) {
        self.state = state
        self.me = me
        self.together = together
        self.relay = relay
        let feel = PuzzleFeel<CheckersMachine.Feel>()
        _feel = State(initialValue: feel)
        _store = State(initialValue: .checkers(client, feel: feel))
    }

    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        BilletSheet("Checkers", subtitle: subtitle) {
            content
                .sheetMenu(isVisible: isPlaying) {
                    Button("New game", systemImage: "arrow.clockwise", role: .destructive) { asksForNew = true }
                        .accessibilityIdentifier("checkersNew")
                }
                .destructiveConfirmation(
                    "Start a new game?",
                    message: together ? "The game on the board ends." : "The game you're on ends for both of you.",
                    action: "Start new game", isPresented: $asksForNew
                ) {
                    store.send(.again)
                }
        } primary: {
            primary
        } secondary: {
            EmptyView()
        }
        .haptic(trigger: feel.count) { _, _ in feel.last.map(Self.haptic) }
        .playLockedPage($locked, state: state)
        .task { open() }
        .onDisappear {
            store.send(.left)
            relay?.clear()
        }
    }

    private static func haptic(_ felt: CheckersMachine.Feel) -> Haptic {
        switch felt {
        case .picked: .selection
        case .moved: .confirm
        case .refused: .wrong
        case .yourTurn: .selection
        case .won: .success
        case .ended: .confirm
        }
    }

    private var isPlaying: Bool {
        if case .playing = store.state { true } else { false }
    }

    @ViewBuilder private var primary: some View {
        switch store.state {
        case .intro(let intro):
            PrimaryButton(intro.last == nil ? "Start" : "New game") {
                guard playGate.allowsNew(.checkers) else {
                    locked = LockedPlay(game: .checkers)
                    return
                }
                store.send(.began(seed: UInt64.random(in: .min ... .max)))
            }
            .accessibilityIdentifier("checkersBegin")
        case .over:
            PrimaryButton("New game") { store.send(.again) }
                .accessibilityIdentifier("checkersAgain")
        case .closed, .loading, .playing:
            EmptyView()
        }
    }

    private func open() {
        relay?.moved = { [store] game, round, move in
            if game == .checkers { store.send(.relayed(round: round, move)) }
        }
        relay?.cursor = { [store] game, round, cursor in
            if game == .checkers { store.send(.cursor(round: round, cursor)) }
        }
        relay?.partnerAway = { [store] in store.send(.partnerLeft) }
        relay?.online = { [store] in store.send(.online) }
        store.send(.opened(CheckersMachine.Seat(me: me, salt: puzzleSalt(), together: together)))
    }

    private var subtitle: String? {
        switch store.state {
        case .playing(let play), .over(let play): play.partnerIsHere ? "\(partner.sentenceStart) is here" : nil
        case .closed, .loading, .intro: nil
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .closed, .loading:
            LoadingState("Setting up the board")
        case .intro(let intro):
            introduce(intro)
        case .playing(let play):
            playing(play)
        case .over(let play):
            over(play)
        }
    }

    // MARK: Intro

    private func introduce(_ intro: CheckersMachine.Intro) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            PuzzleIntroArt(state: state)
            Card {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(together ? "Pass the phone" : "One move at a time")
                        .font(.ourioHeadline)
                        .foregroundStyle(Ink.text)
                    Text(together
                        ? "Playing alone: you hold both sides. Honey moves first."
                        : "Each of you plays from your own phone. When your move is done, \(partner.subject) "
                            + "hears it's their turn, whenever they look.")
                        .font(.ourioBody)
                        .foregroundStyle(Ink.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Captures are a must. Reach the far side to crown a king.")
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !together {
                Text(intro.startsNext ? "You make the first move." : "\(partner.sentenceStart) makes the first move.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
                    .accessibilityIdentifier("checkersWhoStarts")
            }
            if intro.offline {
                Text("The room is out of reach. A game started now stays here until it's back.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    // MARK: Playing

    private func playing(_ play: CheckersMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(turnLine(play))
                    .font(.ourioHeadline)
                    .foregroundStyle(Ink.text)
                    .accessibilityIdentifier("checkersTurn")
                Text(hint(play))
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                    .lineLimit(2, reservesSpace: true)
            }
            CheckersBoardCanvas(play: play) { store.send(.tapped($0)) }
            Legend(partner: partner, together: together)
            if play.sync.unsent {
                Text("Saved on this phone. It goes over to \(partner.subject) once you're online.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    private func turnLine(_ play: CheckersMachine.Play) -> String {
        if together { return play.board.turn == .dark ? "Honey's move" : "Lilac's move" }
        if play.isMyTurn { return play.board.chain == nil ? "Your move" : "Keep jumping" }
        return "\(partner.sentenceStartPossessive) move"
    }

    private func hint(_ play: CheckersMachine.Play) -> String {
        guard play.isMyTurn else { return "You'll hear when it's your turn." }
        if play.board.chain != nil { return "The same piece can take another. Jump again." }
        if play.board.mustCapture { return "A capture is waiting. The ringed pieces can take." }
        return play.selected == nil ? "Tap one of your pieces, then where it goes." : "Tap a dot to move there."
    }

    // MARK: Over

    private func over(_ play: CheckersMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(ending(play))
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("checkersEnding")
            CheckersBoardCanvas(play: play) { _ in }
            Legend(partner: partner, together: together)
        }
    }

    private func ending(_ play: CheckersMachine.Play) -> String {
        switch play.board.outcome {
        case .won(let side) where together: side == .dark ? "Honey won." : "Lilac won."
        case .won(let side) where side == play.mine: "You won!"
        case .won: "\(partner.sentenceStart) won this one."
        case .drawn: "A draw: forty moves each without a capture."
        case nil: ""
        }
    }
}

/// Whose discs are whose, under the board.
private struct Legend: View {
    let partner: PartnerWords
    let together: Bool

    var body: some View {
        HStack(spacing: Space.m) {
            swatch(CheckersBoardCanvas.mine, together ? "Honey" : "Yours")
            swatch(CheckersBoardCanvas.theirs, together ? "Lilac" : partner.sentenceStartPossessive)
            Spacer(minLength: 0)
        }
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
