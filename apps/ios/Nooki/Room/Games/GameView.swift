import FeatureGames
import GamesInterface
import MomentsInterface
import WidgetInterface
import WidgetUI
import SwiftUI
import Design
import UsInterface

/// A mini-game over the room: the whole screen takes the touches for the game, with its title and a close button on
/// top and one tray at the bottom: the hint, the bar and the buttons while it is played, the result once it is done.
/// Nothing else of Home shows meanwhile.
struct GameView: View {
    @State var session: GameSession
    var close: () -> Void
    @State private var touching = false
    @State private var playingAgain = false
    @State private var closingSheet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The hint and the bar sit over the game: past this they would cover the thing to touch.
    static let overlayType = DynamicTypeSize.xxxLarge

    var body: some View {
        ZStack {
            // The touches, the hand and the camera's lens share one space, the whole screen, which is what the room's
            // view fills. Inside a `GeometryReader` a child cannot reach into the safe area, so the reader itself does.
            GeometryReader { proxy in
                ZStack {
                    Color.clear
                        .contentShape(.rect)
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                                .onChanged { value in
                                    session.touch(touching ? .moved : .began, at: value.location)
                                    touching = true
                                }
                                .onEnded { value in
                                    touching = false
                                    session.touch(.ended, at: value.location)
                                    if GameExit.isSwipe(from: value.startLocation, translation: value.translation) { end() }
                                }
                        )
                        .accessibilityHidden(true)

                    if let pointer = session.pointer {
                        CueHand(pointer: pointer).transition(.opacity)
                    }
                }
                .onGeometryChange(for: CGSize.self, of: \.size) { session.resize($0) }
                .onAppear { session.start(viewport: proxy.size) }
            }
            .ignoresSafeArea()

            controls
        }
        .sheet(isPresented: sheetShown, onDismiss: sheetClosed) {
            if let result = session.finished {
                KitchenResultSheet(
                    result: result, again: playAgainFromSheet, done: { sheetShown.wrappedValue = false },
                    plus: session.offersPlus ? { session.askPlus() } : nil)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { session.cardMoved(top: $0) }
            }
        }
    }

    /// The kitchen's result is a sheet of its own (docs/design-decisions.md, Kitchen): the card, its rows and its
    /// buttons arrive in one movement over the system's dimming. The other games keep the tray's card.
    private var resultIsSheet: Bool { session.game == .cook || session.game == .taste }

    private var sheetShown: Binding<Bool> {
        Binding(
            get: { resultIsSheet && session.finished != nil && !playingAgain && !closingSheet },
            set: { shown in if !shown { closingSheet = true } })
    }

    /// Back to the room, by its button or by swiping the sheet down; Cook again starts the next round instead.
    private func sheetClosed() {
        if playingAgain {
            playingAgain = false
            session.playAgain()
        } else if closingSheet {
            closingSheet = false
            end()
        }
    }

    private func playAgainFromSheet() {
        playingAgain = true
    }

    private var controls: some View {
        VStack(spacing: Space.m) {
            HStack(spacing: Space.s) {
                GameTitle(game: session.game)
                Spacer(minLength: 0)
                // The glass sits behind the label and takes no touch itself: over the RealityKit room a glass view
                // on the Button swallows the tap.
                Button("Close", systemImage: "xmark", action: end)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.ourioHeadline)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // Honey, as the system draws close on every sheet.
                    .foregroundStyle(Ink.accentText)
                    .frame(width: Size.control, height: Size.control)
                    .contentShape(.circle)
                    .background { Color.clear.glass(.circle, role: .control).allowsHitTesting(false) }
            }
            .padding(.horizontal, Space.gutter)
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { session.titleMoved(bottom: $0) }

            Spacer(minLength: 0)

            tray
        }
        .padding(.top, Space.s)
        .padding(.bottom, Space.l)
        .animation(reduceMotion ? nil : .spring(duration: 0.45), value: session.finished)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: session.shownHint)
        // The tray's buttons come and go with one spring, so a line and its buttons arrive together.
        .animation(reduceMotion ? nil : Motion.spring(), value: session.action)
        .animation(reduceMotion ? nil : Motion.spring(), value: session.assist)
        .animation(.easeInOut(duration: 0.2), value: session.pointer == nil)
    }

    /// One surface for the round and its result: the tray stays and its contents cross-fade into the result, so the
    /// card, its words and its buttons arrive together.
    @ViewBuilder private var tray: some View {
        let playing = GameTray(
            hint: session.shownHint, bar: session.deck.bar, dial: session.deck.dial,
            setDial: { session.deck.dialMoved($0) }, symbol: session.game.symbol, action: session.action, assist: session.assist, act: session.act, assistAct: session.assistAct)
        // A result shown as a sheet leaves the tray empty under it.
        let toast = resultIsSheet ? nil : session.finished
        if toast != nil || (session.finished == nil && playing.isShown) {
            TraySurface {
                Group {
                    if let result = toast {
                        ResultToast(result: result, again: session.playAgain, done: end).contents
                    } else {
                        playing.contents
                    }
                }
                .transition(.opacity)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { top in
                if toast != nil { session.cardMoved(top: top) }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func end() {
        session.close(close)
    }
}

/// The hint hand over the thing to touch: a honey ring on it, and a hand that taps it, presses and holds it, rubs it
/// or drags from it to where it should go, again and again until the first touch.
private struct CueHand: View {
    let pointer: GamePointer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        let still = reduceMotion
        ZStack {
            Circle()
                .stroke(Color.honey, lineWidth: 3)
                .frame(width: Size.control, height: Size.control)
                .phaseAnimator([false, true]) { ring, big in
                    ring.scaleEffect(still ? 1 : big ? 1.25 : 0.9).opacity(big ? 0.55 : 1)
                } animation: { _ in .easeInOut(duration: 0.8) }
                .position(pointer.from)
            if let to = pointer.to {
                Path { path in
                    path.move(to: pointer.from)
                    path.addLine(to: to)
                }
                .stroke(Color.honey.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 9]))
            }
            hand
        }
        .opacity(arrived ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 0.25)) { arrived = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Sits down and to the right of the point, as a finger on it would.
    private var hand: some View {
        let from = pointer.from
        let to = pointer.to ?? pointer.from
        let offset = CGSize(width: Size.control * 0.35, height: Size.control * 0.45)
        return Image(systemName: "hand.point.up.left.fill")
            .ourioScaledFont(size: 22, weight: .semibold)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(Ink.glassGlyph)
            .frame(width: Size.control, height: Size.control)
            .glass(.circle, role: .bar)
            .keyframeAnimator(initialValue: HandMotion(), repeating: !reduceMotion) { view, motion in
                view
                    .scaleEffect(motion.press)
                    .position(x: from.x + (to.x - from.x) * motion.along + offset.width + motion.rub,
                              y: from.y + (to.y - from.y) * motion.along + offset.height)
            } keyframes: { _ in
                motion
            }
    }

    /// One loop of the hand: a press (held for `hold`), a slide along the drag's path, a rub to and fro.
    @KeyframesBuilder<HandMotion>
    private var motion: some Keyframes<HandMotion> {
        let gesture = pointer.gesture
        let press: (wait: Double, depth: CGFloat, hold: Double, lift: Double) = switch gesture {
        case .tap: (0.5, 0.82, 0.01, 0.45)
        case .hold: (0.4, 0.82, 1.2, 0.4)
        case .rub, .drag: (0.01, 0.86, 1.5, 0.5)
        }
        let along: CGFloat = gesture == .drag ? 1 : 0
        let rub: CGFloat = gesture == .rub ? 14 : 0
        KeyframeTrack(\HandMotion.press) {
            CubicKeyframe(1, duration: press.wait)
            SpringKeyframe(press.depth, duration: 0.2)
            LinearKeyframe(press.depth, duration: press.hold)
            SpringKeyframe(1, duration: press.lift)
        }
        KeyframeTrack(\HandMotion.along) {
            LinearKeyframe(0, duration: 0.3)
            CubicKeyframe(along, duration: 1.2)
            LinearKeyframe(along, duration: 0.5)
        }
        KeyframeTrack(\HandMotion.rub) {
            LinearKeyframe(0, duration: 0.3)
            CubicKeyframe(-rub, duration: 0.3)
            CubicKeyframe(rub, duration: 0.3)
            CubicKeyframe(-rub, duration: 0.3)
            CubicKeyframe(0, duration: 0.3)
            LinearKeyframe(0, duration: 0.5)
        }
    }
}

private struct HandMotion {
    var press: CGFloat = 1
    var along: CGFloat = 0
    var rub: CGFloat = 0
}

/// The game's bottom: one tray with, top to bottom, what to do, how far along, the main action and the quieter one,
/// each the tray's full inner width (`GameTrayTests`). Nothing to show, no tray.
struct GameTray: View {
    var hint: String?
    var bar: GameMeter?
    var dial: GameDial? = nil
    var setDial: (Double) -> Void = { _ in }
    var symbol: String
    var action: String?
    var assist: String?
    var act: () -> Void
    var assistAct: () -> Void

    var isShown: Bool { hint != nil || bar != nil || dial != nil || action != nil || assist != nil }

    var body: some View {
        if isShown {
            TraySurface { contents }
        }
    }

    @ViewBuilder var contents: some View {
        if let hint {
            GoalHint(text: hint)
                .dynamicTypeSize(...GameView.overlayType)
                .transition(.opacity)
                .id(hint)
        } else if bar != nil || dial != nil {
            // The hint's place stays while the game goes on, so the tray keeps its height between steps.
            GoalHint(text: " ")
                .dynamicTypeSize(...GameView.overlayType)
                .hidden()
                .accessibilityHidden(true)
        }
        if let dial {
            GameDialControl(dial: dial, set: setDial)
                .dynamicTypeSize(...GameView.overlayType)
        }
        if let bar {
            GameBar(meter: bar, symbol: symbol)
                .dynamicTypeSize(...GameView.overlayType)
        }
        if let action {
            Button(action: act) { Text(action).frame(maxWidth: .infinity) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("game.action")
        }
        if let assist {
            Button(assist, action: assistAct)
                .buttonStyle(QuietButtonStyle())
                .accessibilityHint("Wipes up the puddle for you")
                .accessibilityIdentifier("game.assist")
        }
    }
}

/// The glass every game's tray and its result stand on: the card's corners and padding, between the gutters.
private struct TraySurface<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: Space.m) { content }
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity)
            // Behind the content and taking no touch: over the RealityKit room a glass view on a Button swallows the tap.
            .background { Color.clear.glass(CardShape(), role: .bar).allowsHitTesting(false) }
            .padding(.horizontal, Space.gutter)
    }
}

/// The game's one goal, in words, at the top of the tray: gone at the first touch and back only to correct.
private struct GoalHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.ourioCallout.weight(.medium))
            .foregroundStyle(Ink.glassGlyph)
            .multilineTextAlignment(.center)
            .lineLimit(2, reservesSpace: true)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("game.hint")
    }
}

/// Which game this is, for VoiceOver only: on screen the room and the tray's icon say it, and a glass capsule with
/// the name read as a button that did nothing.
private struct GameTitle: View {
    let game: MiniGame

    var body: some View {
        Color.clear
            .frame(width: Size.control, height: Size.control)
            .accessibilityElement()
            .accessibilityLabel(game.shortTitle)
            .accessibilityAddTraits(.isHeader)
    }
}

/// How far along, in the tray: an icon, what is filling, the count, and a thick honey meter on a dark track.
private struct GameBar: View {
    let meter: GameMeter
    let symbol: String
    @Environment(\.dynamicTypeSize) private var type

    private var percent: Int { Int((meter.value * 100).rounded()) }

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
            : AnyLayout(HStackLayout(spacing: Space.m))
        layout {
            HStack(spacing: Space.s) {
                Image(systemName: symbol)
                Text(meter.label)
                if type.isAccessibilitySize { Spacer(minLength: Space.s); value }
            }
            .lineLimit(1)
            // The words keep their width and the meter gives way: a cut-off name says nothing.
            .layoutPriority(1)
            track
            if !type.isAccessibilitySize { value }
        }
        .font(.ourioHeadline)
        .foregroundStyle(Ink.glassGlyph)
        .frame(minHeight: Size.control)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.label)
        .accessibilityValue(meter.detail ?? "\(percent) percent")
        .accessibilityIdentifier("game.bar")
    }

    private var value: some View {
        Text(meter.detail ?? "\(percent)%")
            .font(.ourioHeadline)
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private var track: some View {
        Capsule()
            .fill(Ink.glassGlyphSecondary.opacity(0.35))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(.honeyGradient)
                        .frame(width: max(proxy.size.height, proxy.size.width * min(max(meter.value, 0), 1)))
                }
            }
            .frame(height: Space.m)
            .frame(minWidth: Size.control)
    }
}

/// A setting to slide, in the tray: a gauge, a track with the right range in green, a thumb where the finger set it and
/// a thin needle where the machine really runs, then how it reads. The finger drags the thumb or taps the track;
/// VoiceOver swipes it up and down a notch.
private struct GameDialControl: View {
    let dial: GameDial
    let set: (Double) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @State private var width: CGFloat = 0

    private static let trackHeight: CGFloat = 12
    private static let thumb: CGFloat = 24
    private static let needle = CGSize(width: 3, height: 22)

    private var reading: String {
        if dial.band.contains(dial.actual) { return "Just right" }
        return dial.actual < dial.band.lowerBound ? "Too slow" : "Too fast"
    }

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
            : AnyLayout(HStackLayout(spacing: Space.m))
        layout {
            // The name is for VoiceOver; on screen the gauge leaves the track the width its green range needs.
            Image(systemName: "gauge.with.dots.needle.33percent")
            track
            Text(reading)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .font(.ourioHeadline)
        .foregroundStyle(Ink.glassGlyph)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dial.label)
        .accessibilityValue(reading)
        .accessibilityAdjustableAction { direction in
            let notch = 1 / Double(max(dial.notches, 1))
            switch direction {
            case .increment: set(min(dial.value + notch, 1))
            case .decrement: set(max(dial.value - notch, 0))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("game.dial")
    }

    private var track: some View {
        let inset = Self.thumb / 2
        let span = max(width - Self.thumb, 1)
        let x = { (value: Double) in inset + span * CGFloat(min(max(value, 0), 1)) }
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Ink.glassGlyphSecondary.opacity(0.35))
                .frame(height: Self.trackHeight)
            Capsule()
                .fill(Color.sage)
                .frame(width: x(dial.band.upperBound) - x(dial.band.lowerBound), height: Self.trackHeight)
                .offset(x: x(dial.band.lowerBound))
            Capsule()
                .fill(Ink.glassGlyph)
                .frame(width: Self.needle.width, height: Self.needle.height)
                .offset(x: x(dial.actual) - Self.needle.width / 2)
            Circle()
                .fill(.honeyGradient)
                .overlay { Circle().strokeBorder(Ink.glassGlyph, lineWidth: 2) }
                .frame(width: Self.thumb, height: Self.thumb)
                .offset(x: x(dial.value) - inset)
        }
        .frame(minWidth: Size.control * 3, maxWidth: .infinity, minHeight: Size.control, alignment: .leading)
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            set(Double((drag.location.x - inset) / span))
        })
    }
}

/// The finished game, on the tray it was played from: what it came to, what it earned, then back to the room, the
/// main action, and another round under it.
struct ResultToast: View {
    let result: GameResult
    var again: () -> Void
    var done: () -> Void

    var body: some View {
        TraySurface { contents }
    }

    @ViewBuilder var contents: some View {
        Text(result.line(pronouns: CatProfile.pronouns()))
            .font(.ourioTitle)
            .foregroundStyle(Ink.glassGlyph)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            // The card stands over the game: past this the title and the earnings would push the buttons off an SE.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        // Side by side at one width while both fit, else stacked, each the tray's inner width as the buttons are.
        ViewThatFits(in: .horizontal) {
            EqualRow(spacing: Space.s) { earned }
            VStack(spacing: Space.s) { earned }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        PrimaryButton("Back to the room", action: done)
        // A dish is tasted once: there is nothing to play again.
        if result.game != .taste {
            Button(result.game == .cook ? "Cook again" : "Play again", action: again)
                .buttonStyle(QuietButtonStyle())
        }
    }

    @ViewBuilder private var earned: some View {
        ResultStat(title: result.careLabel, id: "game.care") {
            Image(systemName: result.game.symbol)
        }
        // Tasting a dish earns nothing, and says so by leaving the coins out.
        if result.coins > 0 {
            ResultStat(title: "+\(result.coins)", id: "game.coins") { CoinIcon(size: Space.l, relativeTo: .subheadline) }
                .accessibilityLabel("\(result.coins) coins")
        }
    }
}

/// The kitchen's result on the sheet template: the dish's line as the title, what it earned as rows of one grouped
/// section, Cook again as the one action and the sheet's close as the way back to the room.
private struct KitchenResultSheet: View {
    let result: GameResult
    var again: () -> Void
    var done: () -> Void
    /// The quiet Plus line under the rows; nil hides it. Its sheet opens only on a tap.
    var plus: (() -> Void)?

    var body: some View {
        BilletSheet(result.line(pronouns: CatProfile.pronouns()), size: .fit) {
            GroupedSection {
                Row(result.careLabel, symbol: result.game.symbol) {
                    if result.game == .cook { stars }
                }
                .accessibilityIdentifier("game.care")
                // Tasting a dish earns nothing, and says so by leaving the coins out.
                if result.coins > 0 {
                    Row("Coins", symbol: "star.circle.fill") {
                        Text("+\(result.coins)")
                            .font(.ourioHeadline)
                            .monospacedDigit()
                            .foregroundStyle(Ink.text)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(result.coins) coins")
                    .accessibilityIdentifier("game.coins")
                }
            }
            if let plus {
                Button("More recipes with Ourio Plus", action: plus)
                    .buttonStyle(QuietButtonStyle())
                    .frame(maxWidth: .infinity)
                    .accessibilityHint("Shows what Ourio Plus adds")
                    .accessibilityIdentifier("kitchenResultPlus")
            }
        } primary: {
            // One way out, the sheet's close; a dish is tasted once, so tasting has nothing to cook again.
            if result.game == .cook {
                PrimaryButton("Cook again", action: again)
            } else {
                PrimaryButton("Back to the room", action: done)
            }
        }
    }

    /// The dish's stars: the cook's score is its stars out of three (`CookStage.finish`).
    private var stars: some View {
        let count = min(max(Int((Double(result.score) * 3 / 100).rounded()), 0), 3)
        return Text(String(repeating: "★", count: count) + String(repeating: "☆", count: 3 - count))
            .font(.ourioHeadline)
            .foregroundStyle(Ink.text)
            .accessibilityLabel("\(count) of 3 stars")
    }
}

/// One thing the round earned, in a recess of the tray: its mark and a word, centred in its share of the row.
private struct ResultStat<Mark: View>: View {
    let title: String
    let id: String
    @ViewBuilder let mark: Mark

    var body: some View {
        HStack(spacing: Space.xs) {
            mark
                .foregroundStyle(Ink.glassGlyphSecondary)
                .accessibilityHidden(true)
            Text(title).lineLimit(1).monospacedDigit()
        }
        .font(.ourioHeadline)
        .foregroundStyle(Ink.glassGlyph)
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, minHeight: Size.control)
        .wellSurface(.control)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// A row whose items share the width of the widest one, so it reports a width that holds every label in full:
/// an `HStack` of full-width buttons reports the sum of their own widths, and the equal split then cuts the longer.
private struct EqualRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let widest = sizes.map(\.width).max() ?? 0
        let width = widest * CGFloat(subviews.count) + spacing * CGFloat(max(subviews.count - 1, 0))
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return CGSize(width: max(width, offered), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let each = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + (each + spacing) * CGFloat(index)
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: each, height: bounds.height))
        }
    }
}

extension MiniGame {
    fileprivate var symbol: String {
        switch self {
        case .feed: "fork.knife"
        case .water: "drop.fill"
        case .laser: "tennisball.fill"
        case .brush: "paintbrush.fill"
        case .cook: "frying.pan.fill"
        case .taste: "fork.knife"
        }
    }

    fileprivate var shortTitle: String {
        switch self {
        case .feed: "Feed"
        case .water: "Water"
        case .laser: "Play"
        case .brush: "Brush"
        case .cook: "Cook"
        case .taste: "Taste"
        }
    }
}

extension GameResult {
    /// What the round did, with its number where it has one.
    var careLabel: String {
        switch game {
        case .feed: grams.map { "Fed \($0) g" } ?? "Fed"
        case .water: "Fresh water"
        case .laser: pounces.map { $0 == 1 ? "1 pounce" : "\($0) pounces" } ?? "Played"
        case .brush: "Brushed"
        case .cook: "Cooked"
        case .taste: "Tasted"
        }
    }
}
