import Design
import FeatureMischief
import MischiefInterface
import ProfileInterface
import SwiftUI

/// Hide and seek with the toy mouse: look for the one the partner hid, hide one for them with a clue, and see how the
/// last ones went. Nothing here counts down; a mouse waits.
struct MischiefSheet: View {
    let state: HomeState

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.playGate) private var playGate
    @State private var locked: LockedPlay?

    private var model: MischiefModel { state.mischief }
    private var partner: PartnerWords { state.partnerWords }
    private var roomOnScreen: MischiefRoom { state.room.mischief }

    var body: some View {
        BilletSheet("Hide & seek", size: .fit) {
            VStack(alignment: .leading, spacing: Space.section) {
                if isFirstTime { intro }
                if let theirs = model.theirs, !isChoosing { seek(theirs) }
                hide
                if !isChoosing { past }
            }
            .sheetBack("hide & seek", action: isChoosing ? { model.send(.cancelled) } : nil)
        } primary: {
            primary
        } secondary: {
            secondary
        }
        .haptic(trigger: model.mine?.id) { old, new in new != nil && new != old ? .success : nil }
        .accessibilityIdentifier("mischiefSheet")
        .playLockedPage($locked, state: state)
        .onAppear { if opensOnHiding { model.send(.opened(roomOnScreen)) } }
        .onDisappear { model.send(.cancelled) }
    }

    /// Nothing to look for and nothing hidden: the sheet opens on hiding, unless a new game needs Plus.
    private var opensOnHiding: Bool {
        model.mine == nil && model.hiding == .closed && model.theirs == nil && playGate.allowsNew(.mischief)
    }

    /// A hide is a new game of Hide & seek, so past the pair's free one it opens the locked page instead.
    private func startHiding() {
        guard playGate.allowsNew(.mischief) else {
            locked = LockedPlay(game: .mischief)
            return
        }
        model.send(.opened(roomOnScreen))
    }

    private var isChoosing: Bool {
        if case .choosing = model.hiding { true } else { false }
    }

    /// Hiding when a spot is being chosen; otherwise looking for theirs, or hiding one when there is none.
    @ViewBuilder private var primary: some View {
        switch model.hiding {
        case .choosing(let draft):
            PrimaryButton("Hide it", symbol: "checkmark") {
                model.send(.submitted)
                if state.mischief.mine != nil { dismiss() }
            }
            .disabled(!draft.canHide)
            .accessibilityIdentifier("mischiefSubmit")
        case .closed:
            if model.theirs != nil {
                PrimaryButton("Go look", symbol: "magnifyingglass") {
                    model.beginHunt()
                    dismiss()
                }
                .accessibilityIdentifier("mischiefGoLook")
            } else if model.mine == nil {
                hideButton
            }
        }
    }

    @ViewBuilder private var secondary: some View {
        if case .closed = model.hiding, model.theirs != nil, model.mine == nil {
            SecondaryButton("Hide one for \(partner.subject)", style: .quiet) { startHiding() }
                .accessibilityIdentifier("mischiefHide")
        }
    }

    private var hideButton: some View {
        PrimaryButton("Hide the mouse for \(partner.subject)", symbol: "sparkle.magnifyingglass") {
            startHiding()
        }
        .accessibilityIdentifier("mischiefHide")
    }

    /// Nothing hidden yet either way: the game is new to this pair.
    private var isFirstTime: Bool { model.mine == nil && model.theirs == nil && model.over.isEmpty }

    private var intro: some View {
        Text("Hide the toy mouse in one of your rooms and leave a clue. \(partner.sentenceStart) taps spots to look, and "
            + "each look says warm or cold. A mouse waits as long as it takes.")
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func seek(_ hide: MischiefHide) -> some View {
        Card(warm: true) {
            VStack(alignment: .leading, spacing: Space.m) {
                Text("\(partner.sentenceStart) hid the mouse for you")
                    .font(.ourioValue)
                    .foregroundStyle(Ink.text)
                Text("It is somewhere in the \(hide.spot.room.title). Tap spots to look; each look says warm or cold.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
                if let line = hide.line {
                    Text("Clue: “\(line)”")
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var hide: some View {
        switch model.hiding {
        case .choosing(let draft): chooser(draft)
        case .closed:
            if let mine = model.mine {
                VStack(alignment: .leading, spacing: Space.m) {
                    SectionHeader("Your mouse", symbol: "sparkle.magnifyingglass")
                    Card {
                        VStack(alignment: .leading, spacing: Space.m) {
                            Text("Hidden \(mine.spot.phrase) in the \(mine.spot.room.title). Waiting for \(partner.subject).")
                                .font(.ourioCallout)
                                .foregroundStyle(Ink.text)
                            if let line = mine.line {
                                Text("Your clue: “\(line)”")
                                    .font(.ourioCallout)
                                    .foregroundStyle(Ink.textSecondary)
                            }
                            SecondaryButton("Hide it somewhere else", symbol: "arrow.triangle.2.circlepath") {
                                startHiding()
                            }
                        }
                    }
                }
            }
        }
    }

    private func chooser(_ draft: MischiefHideMachine.Draft) -> some View {
        VStack(alignment: .leading, spacing: Space.section) {
            ForEach(roomsFirstOnScreen, id: \.self) { room in
                let spots = model.spots(in: room)
                if !spots.isEmpty { spotGrid(room, spots: spots, draft: draft) }
            }
            Field("A clue for \(partner.subject) (optional)", text: line(draft))
                .accessibilityIdentifier("mischiefLine")
        }
    }

    /// The room on screen, then the other.
    private var roomsFirstOnScreen: [MischiefRoom] {
        [roomOnScreen] + MischiefRoom.allCases.filter { $0 != roomOnScreen }
    }

    private func spotGrid(_ room: MischiefRoom, spots: [MischiefSpot], draft: MischiefHideMachine.Draft) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("In the \(room.title)", symbol: room == .living ? "sofa.fill" : "bed.double.fill")
            // Two spot names fit side by side only below the accessibility sizes.
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: columns),
                      spacing: Space.s) {
                ForEach(spots, id: \.self) { spot in
                    SpotChip(spot: spot, picked: draft.spot == spot) { model.send(.picked(spot)) }
                }
            }
        }
    }

    private func line(_ draft: MischiefHideMachine.Draft) -> Binding<String> {
        Binding(get: { draft.line }, set: { model.send(.wrote($0)) })
    }

    @ViewBuilder private var past: some View {
        let over = Array(model.over.prefix(3))
        if !over.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionHeader("Lately", symbol: "clock")
                ForEach(over, id: \.hide.id) { item in
                    Card { MischiefResultLine(hide: item.hide, status: item.status, model: model, partner: partner) }
                }
            }
        }
    }
}

/// One finished hide, in words.
private struct MischiefResultLine: View {
    let hide: MischiefHide
    let status: MischiefStatus
    let model: MischiefModel
    let partner: PartnerWords

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(headline)
                .font(.ourioCallout.weight(.semibold))
                .foregroundStyle(Ink.text)
            if let line = hide.line, case .found = status {
                Text("“\(line)”")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    private var headline: String {
        let hider = model.isMine(hide) ? "your" : partner.possessive
        switch status {
        case .found(let found):
            let who = found.by == hide.by ? "" : (model.isMine(hide) ? partner.subject : "You")
            return "\(who) found \(hider) mouse \(hide.spot.phrase) in \(MischiefTime.spoken(seconds: found.seconds))"
                .trimmingCharacters(in: .whitespaces).capitalizedFirst
        case .turnedUp: return "\(hider.capitalizedFirst) mouse turned up by the door"
        case .hidden, .replaced: return ""
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

struct SpotChip: View {
    let spot: MischiefSpot
    let picked: Bool
    var pick: () -> Void

    /// The symbol's column grows with the text, so a large size never pushes it past the chip's edge.
    @ScaledMetric(relativeTo: .callout) private var symbolWidth = 24

    var body: some View {
        Button(action: pick) {
            HStack(spacing: Space.s) {
                Image(systemName: spot.symbol)
                    .foregroundStyle(Ink.accentText)
                    .frame(width: symbolWidth)
                Text(spot.title)
                    .font(.ourioCallout.weight(.semibold))
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, minHeight: Size.button, alignment: .leading)
            .cardSurface(state: picked ? .selected : .rest)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(spot.title)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .haptic(trigger: picked) { _, now in now ? .selection : nil }
    }
}
