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
    @Environment(\.playGate) private var playGate
    @State private var locked: LockedPlay?

    init(state: HomeState, client: PuzzleClient, me: String, together: Bool, relay: PuzzleRelay?) {
        self.state = state
        self.me = me
        self.together = together
        self.relay = relay
        let feel = PuzzleFeel<ShelfMachine.Feel>()
        _feel = State(initialValue: feel)
        _store = State(initialValue: .shelf(client, feel: feel))
    }

    /// The tall shelf takes at least this share of the visible height. On an SE that is all it gets, so
    /// the things to place stay in view under it.
    private static let boardShare = 0.5
    /// Room the rest of a turn takes at the default text size: the cat's line over the shelf, the things,
    /// Turn and Ask, and the partner's line under it. A taller phone gives the shelf whatever is left.
    @ScaledMetric(relativeTo: .callout) private var besideBoard: CGFloat = 340
    /// Chip cells narrower than this fall to fewer columns; "Photo frame" with its picture fits one.
    @ScaledMetric(relativeTo: .callout) private var chipWidth: CGFloat = 112
    /// The held thing's shape inside Turn, the size of the pill's own symbols.
    @ScaledMetric(relativeTo: .callout) private var turnGlyph: CGFloat = 22

    private var cat: String { CatProfile.name() }
    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        BilletSheet("A way up", subtitle: subtitle) {
            content
        } primary: {
            primary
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

    private static func haptic(_ felt: ShelfMachine.Feel) -> Haptic {
        switch felt {
        case .put: .confirm
        case .lifted: .selection
        case .refused: .wrong
        case .done: .success
        }
    }

    /// A thing picked up from the tray or turned in the hand is a selection. Putting it down lets go of it,
    /// which `Feel.put` already plays.
    private static func haptic(from old: ShelfMachine.State, to new: ShelfMachine.State) -> Haptic? {
        guard case .playing(let before) = old, case .playing(let after) = new else { return nil }
        guard let held = after.held, held != before.held else { return nil }
        return .selection
    }

    @ViewBuilder private var primary: some View {
        switch store.state {
        case .intro(let intro):
            PrimaryButton(intro.last == nil ? "Play" : "Another shelf",
                          symbol: intro.last == nil ? "play.fill" : "books.vertical.fill") {
                guard playGate.allowsNew(.shelf) else {
                    locked = LockedPlay(game: .shelf)
                    return
                }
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
        GameIntro(introLine(intro)) {
            GameIntroPoster(state: state, game: .shelf)
        } detail: {
            if intro.offline {
                Text("The room is out of reach. A shelf started now stays here until it's back.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                    .multilineTextAlignment(.center)
            } else {
                // Words, not a capsule: nothing here to tap.
                Text(together ? "Pass the phone between you." : "You and \(partner.subject), half each.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func introLine(_ intro: ShelfMachine.Intro) -> String {
        intro.last == nil
            ? "Put every thing on the shelf and leave \(cat) a way up to the nook."
            : "\(cat) is asleep in the nook. Pack another shelf?"
    }

    // MARK: Playing

    private func playing(_ play: ShelfMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: line(play))
            ShelfBoardCanvas(board: play.board, isMine: { isMine($0, play) }, hint: play.outline) {
                store.send(.tapped($0))
            }
            .containerRelativeFrame(.vertical) { length, _ in boardHeight(length) }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("shelfBoard")
            controls(play)
            tray(play)
            if !play.theirs.isEmpty, !together {
                theirsLine(play)
            }
            if play.sync.unsent {
                Text("Saved on this phone. It goes over to \(partner.subject) once you're online.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    /// The shelf's height for a visible height of `length`: whatever the rest of a turn leaves, and never
    /// less than `boardShare` of it.
    private func boardHeight(_ length: CGFloat) -> CGFloat {
        max(length * Self.boardShare, length - besideBoard)
    }

    private func isMine(_ piece: ShelfPiece, _ play: ShelfMachine.Play) -> Bool {
        play.hand.map { piece.owner == $0 } ?? (piece.owner == .first)
    }

    private func ownerTint(_ piece: ShelfPiece, _ play: ShelfMachine.Play) -> Color {
        isMine(piece, play) ? ShelfBoardCanvas.mine : ShelfBoardCanvas.theirs
    }

    /// Turn and Ask, right under the shelf and always both there, so neither moves when a thing is picked
    /// or put down. Turn shows the held thing's shape as it will land.
    private func controls(_ play: ShelfMachine.Play) -> some View {
        HStack(spacing: Space.m) {
            Button {
                store.send(.turned)
            } label: {
                Label {
                    Text("Turn")
                } icon: {
                    if let piece = play.heldPiece, let held = play.held {
                        ShelfShapeGlyph(shape: piece.shape.turned(held.turns), tint: ownerTint(piece, play),
                                        side: turnGlyph)
                    } else {
                        Image(systemName: "rotate.right")
                    }
                }
            }
            .buttonStyle(ToggleButtonStyle(isOn: false))
            .disabled(play.held == nil)
            .firstMoveCue(Self.isTurn(play.coach))
            .accessibilityIdentifier("shelfTurn")
            // The same style as Turn beside it, as Sudoku's Pencil, Erase and Ask share one.
            Button {
                store.send(.askedCat)
            } label: {
                Label("Ask \(cat)", systemImage: "pawprint.fill")
            }
            .buttonStyle(ToggleButtonStyle(isOn: false))
            .accessibilityIdentifier("shelfAsk")
        }
        .labelStyle(.titleAndIcon)
        // Turn and Ask share one row; past xxLarge they would be cut.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
            LazyVGrid(columns: [GridItem(.adaptive(minimum: chipWidth), spacing: Space.s)], spacing: Space.s) {
                ForEach(play.tray) { piece in
                    FilterChip(piece.thing.title, symbol: piece.thing.symbol,
                               isSelected: play.held?.id == piece.id, fullWidth: true,
                               tint: together ? ownerTint(piece, play) : nil) {
                        store.send(.picked(piece.id))
                    }
                    .firstMoveCue(play.coach == .pick(piece: piece.id))
                    .accessibilityIdentifier("shelfPiece\(piece.id)")
                }
            }
        }
    }

    /// One line in the partner's colour: how many of theirs are still off the shelf, and what they hold.
    /// The names are read out, not printed: a list of six things wrapped under the tray.
    private func theirsLine(_ play: ShelfMachine.Play) -> some View {
        let names = play.theirs.map(\.thing.title).formatted(.list(type: .and))
        let holding = play.partnerHolds.flatMap(play.level.piece)
        let count = play.theirs.count
        let left = "\(count) still \(partner.possessive) to place"
        let text = holding.map { "\(left) · holding the \($0.thing.title.lowercased())" } ?? left
        return Label {
            Text(text)
                .lineLimit(1)
                .minimumScaleFactor(CatLine.shrinkFloor)
        } icon: {
            Image(systemName: "circle.fill")
                .foregroundStyle(ShelfBoardCanvas.theirs)
                .imageScale(.small)
        }
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Still \(partner.possessive) to place: \(names).")
        .accessibilityIdentifier("shelfTheirs")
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
        if play.cat == .watching, let coach = play.coach {
            return Self.line(coach)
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

    /// The first move, said by the cat while the shelf rings what to touch.
    private static func line(_ coach: ShelfMachine.Coach) -> String {
        switch coach {
        case .pick: "Start with the glowing thing below: tap it to pick it up."
        case .turn: "Tap Turn until it matches the dashed outline."
        case .place: "Now tap the dashed outline to put it on the shelf."
        }
    }

    private static func isTurn(_ coach: ShelfMachine.Coach?) -> Bool {
        if case .turn = coach { true } else { false }
    }

    // MARK: Done

    private func done(_ play: ShelfMachine.Play) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: state, line: "Packed, and there's a way up. \(cat) climbs to the nook and falls asleep.")
            ShelfBoardCanvas(board: play.board, isMine: { isMine($0, play) }, climbing: true) { _ in }
                .containerRelativeFrame(.vertical) { length, _ in boardHeight(length) }
                .frame(maxWidth: .infinity)
        }
    }
}
