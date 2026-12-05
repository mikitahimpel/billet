import Design
import FeaturePuzzles
import ProfileInterface
import PuzzlesInterface
import SwiftUI

/// A way up, as a sheet over the Us tab: the cat's shelf, packed by two, each with their own things
/// in hand. Done when everything is on the shelf and the cat can still climb to the nook.
struct ShelfScreen: View {
    let state: HomeState
    let me: String
    /// Both hands on this phone: there is no partner to play the other.
    let together: Bool
    let relay: PuzzleRelay?

    @State private var store: ShelfStore
    @State private var feel: PuzzleFeel<ShelfMachine.Feel>

    init(state: HomeState, client: PuzzleClient, me: String, together: Bool, relay: PuzzleRelay?) {
        self.state = state
        self.me = me
        self.together = together
        self.relay = relay
        let feel = PuzzleFeel<ShelfMachine.Feel>()
        _feel = State(initialValue: feel)
        _store = State(initialValue: .shelf(client, feel: feel))
    }

    /// The tall shelf takes at most this share of the visible height, so the things to place stay
    /// in view under it on an SE.
    private static let boardShare = 0.5

    private var cat: String { CatProfile.name() }
    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        BilletSheet("A way up", subtitle: subtitle, alignment: alignment) {
            VStack(alignment: .leading, spacing: Space.l) {
                content
            }
        } primary: {
            primary
        } secondary: {
            EmptyView()
        }
        .haptic(trigger: feel.count) { _, _ in feel.last.map(Self.haptic) }
        .task { open() }
        .onDisappear {
            store.send(.left)
            relay?.clear()
        }
    }

    private static func haptic(_ felt: ShelfMachine.Feel) -> Haptic {
        switch felt {
        case .put: .confirm
        case .lifted: .selection
        case .refused: .wrong
        case .done: .success
        }
    }

    private var alignment: SheetAlignment {
        switch store.state {
        case .closed, .loading, .intro: .center
        case .playing, .done: .top
        }
    }

    @ViewBuilder private var primary: some View {
        switch store.state {
        case .intro(let intro):
            PrimaryButton(intro.last == nil ? "Start a shelf" : "Another shelf", symbol: "books.vertical.fill") {
                store.send(.began(seed: UInt64.random(in: .min ... .max)))
            }
            .accessibilityIdentifier("shelfBegin")
        case .done:
            PrimaryButton("Another shelf", symbol: "books.vertical.fill") { store.send(.again) }
                .accessibilityIdentifier("shelfAgain")
        case .closed, .loading, .playing:
            EmptyView()
        }
    }

    private func open() {
        relay?.moved = { [store] game, round, move in
            if game == .shelf { store.send(.relayed(round: round, move)) }
        }
        relay?.cursor = { [store] game, round, cursor in
            if game == .shelf { store.send(.cursor(round: round, cursor)) }
        }
        relay?.partnerAway = { [store] in store.send(.partnerLeft) }
        relay?.online = { [store] in store.send(.online) }
        store.send(.opened(ShelfMachine.Seat(me: me, salt: puzzleSalt(), together: together)))
    }

    private var subtitle: String? {
        switch store.state {
        case .playing(let play), .done(let play): play.partnerIsHere ? "\(partner.sentenceStart) is here" : nil
        case .closed, .loading, .intro: nil
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .closed, .loading:
            LoadingState("Opening the shelf")
        case .intro(let intro):
            introduce(intro)
        case .playing(let play):
            playing(play)
        case .done(let play):
            done(play)
        }
    }

    // MARK: Intro

    private func introduce(_ intro: ShelfMachine.Intro) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            if let last = intro.last {
                CatLine(state: state, line: "\(cat) climbed all the way up and is asleep in the nook.")
                ShelfBoardCanvas(board: last, isMine: { _ in true }, climbing: true) { _ in }
                    .containerRelativeFrame(.vertical) { length, _ in length * Self.boardShare }
                    .frame(maxWidth: .infinity)
            } else {
                PuzzleIntroArt(state: state)
                CatLine(state: state, line: "\(cat) wants to nap in the nook at the top of the shelf. Put all your "
                    + "things on it, and leave a way up from the door.", avatar: false)
            }
            Card {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(together ? "Pass the phone" : "Half the things are yours")
                        .font(.ourioHeadline)
                        .foregroundStyle(Ink.text)
                    Text(together
                        ? "Both hands are on this phone: the honey things are one of you, the lilac the other's."
                        : "Only you can put yours on the shelf, only \(partner.subject) theirs. Either of you can take "
                            + "anything off; it goes back to its owner. Nothing is timed.")
                        .font(.ourioBody)
                        .foregroundStyle(Ink.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if intro.offline {
                Text("The room is out of reach. A shelf started now stays here until it's back.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    // MARK: Playing

    private func playing(_ play: ShelfMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: line(play))
            ShelfBoardCanvas(board: play.board, isMine: { isMine($0, play) }, hint: hint(play)) {
                store.send(.tapped($0))
            }
            .containerRelativeFrame(.vertical) { length, _ in length * Self.boardShare }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("shelfBoard")
            tray(play)
            if !play.theirs.isEmpty, !together {
                Text(theirsLine(play))
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if play.sync.unsent {
                Text("Saved on this phone. It goes over to \(partner.subject) once you're online.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    private func isMine(_ piece: ShelfPiece, _ play: ShelfMachine.Play) -> Bool {
        play.hand.map { piece.owner == $0 } ?? (piece.owner == .first)
    }

    private func hint(_ play: ShelfMachine.Play) -> Int? {
        if case .pointing(let piece) = play.cat { piece } else { nil }
    }

    @ViewBuilder private func tray(_ play: ShelfMachine.Play) -> some View {
        if play.tray.isEmpty {
            Text(play.board.loose.isEmpty ? "Everything is on the shelf." : "All yours are on the shelf.")
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
        } else {
            Text(together ? "Things to place" : "Your things")
                .font(.ourioHeadline)
                .foregroundStyle(Ink.text)
            FlowRow {
                ForEach(play.tray) { piece in
                    FilterChip(piece.thing.title, symbol: piece.thing.symbol,
                               isSelected: play.held?.id == piece.id) {
                        store.send(.picked(piece.id))
                    }
                    .accessibilityIdentifier("shelfPiece\(piece.id)")
                }
            }
        }
        HStack(spacing: Space.m) {
            if let piece = play.heldPiece, let held = play.held {
                ShelfShapeGlyph(shape: piece.shape.turned(held.turns), tint: isMine(piece, play)
                    ? ShelfBoardCanvas.mine : ShelfBoardCanvas.theirs)
                PillButton("Turn", symbol: "rotate.right") { store.send(.turned) }
                    .accessibilityIdentifier("shelfTurn")
            }
            Spacer(minLength: 0)
            PillButton("Ask \(cat)", symbol: "pawprint.fill") { store.send(.askedCat) }
                .accessibilityIdentifier("shelfAsk")
        }
        // The held shape, Turn and Ask share one row; past xxLarge they would be cut.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func theirsLine(_ play: ShelfMachine.Play) -> String {
        let names = play.theirs.map(\.thing.title).formatted(.list(type: .and))
        if let holding = play.partnerHolds.flatMap(play.level.piece) {
            return "\(partner.sentenceStart) is holding the \(holding.thing.title.lowercased()). Still theirs to place: \(names)."
        }
        return "Still \(partner.possessive) to place: \(names)."
    }

    private func line(_ play: ShelfMachine.Play) -> String {
        if let refused = play.refused {
            switch refused {
            case .sticksOut: return "That would stick out of the shelf."
            case .onTop: return "Something is already there."
            case .blocksDoor: return "That's \(cat)'s door: it has to stay free."
            case .blocksNook: return "That's the nook \(cat) wants to nap in."
            }
        }
        switch play.cat {
        case .watching:
            return play.held == nil
                ? "Pick a thing, then tap the shelf where it goes. Tap something on the shelf to take it off."
                : "Tap the shelf where it goes. Turn it first if it needs to."
        case .pleased: return "\(cat) can still get to the top. The lit squares are the way up."
        case .worried: return "\(cat) can't get up any more: the way is closed."
        case .stuck: return "Everything is on, but \(cat) can't get up. Take something off and try another spot."
        case .pointing: return "\(cat) sniffs at a spot: the dashed outline."
        case .waiting:
            return together ? "Nothing left to place." : "Yours are all on. Now it's \(partner.possessive) turn with theirs."
        case .greeting: return "\(partner.sentenceStart) just opened the shelf."
        case .climbing: return "\(cat) climbs all the way up."
        }
    }

    // MARK: Done

    private func done(_ play: ShelfMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: "Packed, and there's a way up. \(cat) climbs to the nook and falls asleep.")
            ShelfBoardCanvas(board: play.board, isMine: { isMine($0, play) }, climbing: true) { _ in }
                .containerRelativeFrame(.vertical) { length, _ in length * Self.boardShare }
                .frame(maxWidth: .infinity)
        }
    }
}
