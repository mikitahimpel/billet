import Design
import FeatureMischief
import MischiefInterface
import ProfileInterface
import SwiftUI

/// Over the room while the partner's mouse is hunted: the partner's clue, where to look and how warm the last look
/// was. The cat only watches; the seeker's tap finds the mouse.
struct HuntStrip: View {
    let state: HomeState
    /// The room on screen.
    let room: MischiefRoom
    /// Switches to the room the mouse is in, through the room switch's own way.
    var goTo: (MischiefRoom) -> Void
    @Environment(\.haptics) private var haptics

    private var model: MischiefModel { state.mischief }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            switch model.hunt {
            case .hunting(let hunt): hunting(hunt)
            case .found(let found): foundCard(found)
            case .idle: EmptyView()
            }
        }
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .animation(Motion.spring(0.3), value: model.hunt)
        // Warmer is felt harder, so the hunt keeps its own impacts instead of `Haptic`'s five; it still follows
        // the switch.
        .sensoryFeedback(trigger: model.hunt) { _, hunt in haptics.isEnabled ? Self.feedback(hunt) : nil }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("huntStrip")
    }

    private func hunting(_ hunt: MischiefHuntMachine.Hunt) -> some View {
        let partner = state.partnerWords
        let target = hunt.hide.spot.room
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.clue(hunt.hide, partner: partner))
                    .font(.ourioCallout.weight(.semibold))
                    .foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.s)
                Button("Not now") { model.send(.leave) }
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.text)
                    .frame(minHeight: Size.control)
                    .accessibilityHint("The mouse stays hidden")
                    .accessibilityIdentifier("huntLeave")
            }
            if target == room {
                Text(Self.words(hunt))
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("huntWords")
                chips(hunt)
            } else {
                PillButton("Go to the \(target.title)", symbol: "arrow.left.arrow.right") { goTo(target) }
                    .accessibilityIdentifier("huntGoToRoom")
            }
        }
    }

    private func chips(_ hunt: MischiefHuntMachine.Hunt) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.s) {
                ForEach(model.spots(around: hunt.hide.spot), id: \.self) { spot in
                    let looked = hunt.looks.first { $0.spot == spot }
                    LookChip(spot: spot, warmth: looked?.warmth) { model.look(at: spot) }
                        .disabled(looked != nil)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func foundCard(_ found: MischiefHuntMachine.Found) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Found it \(found.hide.spot.phrase)!")
                .font(.ourioValue)
                .foregroundStyle(Ink.text)
            Text("\(MischiefTime.spoken(seconds: found.seconds)), \(found.tries == 1 ? "first try" : "\(found.tries) tries")")
                .font(.ourioCallout)
                .foregroundStyle(Ink.text)
            PillButton("Done", symbol: "checkmark") { model.send(.dismissed) }
                .accessibilityIdentifier("huntDone")
        }
        .accessibilityIdentifier("huntFound")
    }

    /// A look answers in the hand: the closer, the firmer; a find is a success.
    static func feedback(_ hunt: MischiefHuntMachine.State) -> SensoryFeedback? {
        switch hunt {
        case .found: return .success
        case .idle: return nil
        case .hunting(let hunt):
            guard let last = hunt.last else { return nil }
            switch last.warmth {
            case .hot: return .impact(weight: .heavy)
            case .warm: return .impact(weight: .medium)
            case .cool: return .impact(weight: .light)
            case .cold: return .selection
            }
        }
    }

    /// The hider's clue, or where they hid it when they left none.
    static func clue(_ hide: MischiefHide, partner: PartnerWords) -> String {
        guard let line = hide.line else { return "\(partner.sentenceStart) hid the mouse in the \(hide.spot.room.title)." }
        return "\(partner.sentenceStartPossessive) clue: “\(line)”"
    }

    static func words(_ hunt: MischiefHuntMachine.Hunt) -> String {
        if hunt.showsTail { return "Its tail is sticking out. Can you spot it?" }
        guard let last = hunt.last else { return "Tap a spot to look there." }
        switch last.warmth {
        case .cold: return "Cold. Nowhere near."
        case .cool: return "Cool. Not far off."
        case .warm: return "Warm! Close by."
        case .hot: return "Hot! Right next to it."
        }
    }
}

private struct LookChip: View {
    let spot: MischiefSpot
    let warmth: Warmth?
    var look: () -> Void

    var body: some View {
        PillButton(spot.title, symbol: spot.symbol, action: look)
            .opacity(warmth == nil ? 1 : 0.5)
            .accessibilityLabel(warmth.map { "\(spot.title), \(Self.spoken($0))" } ?? spot.title)
            .accessibilityIdentifier("look-\(spot.rawValue)")
    }

    private static func spoken(_ warmth: Warmth) -> String {
        switch warmth {
        case .cold: "cold"
        case .cool: "cool"
        case .warm: "warm"
        case .hot: "hot"
        }
    }
}
