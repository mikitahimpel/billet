import BilletKit
import FeatureUs
import MomentsInterface
import WidgetInterface
import WidgetUI
import PhotosUI
import SwiftUI
import Design
import TipKit
import UsInterface
import WidgetOffersInterface
import enum Wire.EarnAmount

struct TabBar: View {
    let state: HomeState
    /// The finger on the bar, as `TabScrubLayer` reads it.
    let touch: Store<TabBarMachine>
    /// The capsule's frame in `HomeView.space`, where the layer that takes its touches lies over it.
    @Binding var capsule: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let tabs = HomeTab.allCases
    static let inset: CGFloat = 6
    static let slot: CGFloat = 54
    /// The bar's height, which Home keeps clear under every tab's page.
    static let height = slot + inset * 2
    /// The lens is the selection grown by this much, so it stands proud of the bar as the system's does.
    static let lensScale: CGFloat = 1.25
    /// The glyphs seen through the lens, a little larger than the bar's.
    private static let magnification: CGFloat = 1.1
    /// While held the bar swells by this much, about a point near its trailing end, so the trailing edge moves
    /// under a point and never comes within `GlassMetrics.blend` of the "+".
    static let swell: CGFloat = 1.03
    static let swellAnchor = UnitPoint(x: 0.9, y: 0.5)

    /// The tabs only navigate; adding lives in its own button beside them, as iOS 26 places search.
    var body: some View {
        // One container, so the bar and the "+" sample the room together and read as one piece of glass.
        GlassGroup {
            HStack(spacing: GlassMetrics.gap) {
                HStack(spacing: 0) {
                    ForEach(Self.tabs, id: \.self) { tab in
                        switch tab {
                        case .moments: item(tab).hint(MomentsHint(), arrowEdge: .bottom, target: Capsule())
                        case .shop: item(tab).hint(ShopHint(), arrowEdge: .bottom, target: Capsule())
                        case .world, .us: item(tab)
                        }
                    }
                }
                .mask(alignment: .leading) { underLens }
                .background(alignment: .leading) { pill }
                .padding(Self.inset)
                .contentShape(.capsule)
                // Without the layer (a game, the perf arm without bars) a tap still never reaches the room.
                .onTapGesture {}
                .glass(.capsule, role: .bar)
                .scaleEffect(lensShown ? Self.swell : 1, anchor: Self.swellAnchor)
                // Outside the swell, so the frame the layer lies over stays put while the bar is held.
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(HomeView.space)) }) { capsule = $0 }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("tabbar")

                AddButton(state: state)
            }
            // The gap between the bar and the "+", and anything else in the row, belongs to the bar: a tap there
            // never reaches the room underneath.
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture {}
                    .accessibilityHidden(true)
            }
        }
        // A light tap each time the lens crosses onto another tab, as the system bar gives.
        .haptic(.selection, trigger: touch.state.lens?.tab ?? state.tab)
    }

    /// Under Reduce Motion there is no lens: the pill moves from slot to slot under the finger.
    private var lensShown: Bool { touch.state.lens != nil && !reduceMotion }

    private var row: CGFloat { max(capsule.width - Self.inset * 2, 0) }
    private var slotWidth: CGFloat { row / CGFloat(Self.tabs.count) }

    /// The tab the pill and the glyphs mark while the lens is away: the selected one, or under Reduce Motion the one
    /// under the finger.
    private var marked: HomeTab { touch.state.lens?.tab ?? state.tab }

    /// Where the selection's centre is along the row, as a fraction of it: under the finger while held, else on the
    /// marked tab.
    private var center: Double {
        guard let lens = touch.state.lens, !reduceMotion else { return marked.barCenter }
        return lens.center
    }

    /// One pill for the whole row, moved by an offset, so no view comes or goes inside the glass. While the lens is up
    /// it travels hidden under it, and when the finger lifts the two settle on the tab together.
    private var pill: some View {
        Capsule()
            .fill(Ink.glassSelection)
            .overlay { Capsule().strokeBorder(Ink.selectionRim, lineWidth: 1) }
            .frame(width: slotWidth, height: Self.slot)
            .modifier(SlidingPill(tab: marked, slides: !reduceMotion))
            .offset(x: row * center - slotWidth / 2)
            .opacity(lensShown ? 0 : 1)
    }

    /// The bar's glyphs with the lens's shape cut out of them: the lens draws its own on top of its glass, and glyphs
    /// left under the clear glass would show through it bent.
    private var underLens: some View {
        ZStack(alignment: .leading) {
            Rectangle()
            Capsule()
                .frame(width: slotWidth * Self.lensScale, height: Self.slot * Self.lensScale)
                .offset(x: row * center - slotWidth * Self.lensScale / 2)
                .opacity(lensShown ? 1 : 0)
                .blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    /// The glyphs as the lens shows them: all selected, magnified about the lens's centre, in the bar's places.
    /// `center` is the lens's centre along a row `row` wide.
    static func throughLens(row: CGFloat, center: Double) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { glyph($0, shown: true) }
        }
        .frame(width: row)
        .scaleEffect(magnification, anchor: UnitPoint(x: center, y: 0.5))
    }

    private static func glyph(_ tab: HomeTab, shown: Bool) -> some View {
        let dusk = Look.current == .dusk
        return VStack(spacing: 3) {
            Image(systemName: dusk ? tab.symbol(filled: shown) : tab.symbol)
                .ourioScaledFont(size: 18, weight: .semibold, design: dusk ? .rounded : .default)
            Text(tab.title)
                .ourioScaledFont(size: 11, weight: dusk && shown ? .semibold : .medium, relativeTo: .caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        // The bar keeps its height: past this size its labels show in the large content viewer instead.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .foregroundStyle(shown ? Ink.glassGlyph : Ink.glassGlyphSecondary)
        .frame(maxWidth: .infinity)
        .frame(height: Self.slot)
    }

    /// While the lens is up every glyph under the glass is unselected; the lens shows its own.
    private func item(_ tab: HomeTab) -> some View {
        Self.glyph(tab, shown: !lensShown && marked == tab)
            // The drag on the bar does the switching; VoiceOver and the UI tests get each tab as a button.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tab.title)
            .accessibilityShowsLargeContentViewer {
                Label(tab.title, systemImage: tab.symbol)
            }
            .accessibilityAddTraits(state.tab == tab ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { state.tab = tab }
    }
}

/// The bar's touches, as a layer over the capsule rather than a gesture of the bar's, so the glass under it never takes
/// part in a touch. A press anywhere on the bar raises the lens under the finger and shows that tab at once, since a
/// tap lasts about a tenth of a second and a switch that waited for its end would come that late. A slide carries the
/// lens with the finger, past the ends on a rubber band, and the page stays put until the finger lifts, when the lens
/// settles on the nearest tab and that tab is shown. A cancelled gesture settles the same way.
struct TabScrubLayer: View {
    let state: HomeState
    let touch: Store<TabBarMachine>
    let capsule: CGRect
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            .frame(width: capsule.width, height: capsule.height)
            .contentShape(.capsule)
            .gesture(BarTouch(moved: follow, lifted: lift))
            // A UIKit recognizer doesn't take a touch from SwiftUI's gestures, so the room's taps under the bar would
            // fire too; SwiftUI's own drag here claims every touch on the bar, beside the recognizer.
            .simultaneousGesture(DragGesture(minimumDistance: 0))
            .overlay(alignment: .leading) { lens }
            .offset(x: capsule.minX, y: capsule.minY)
            .accessibilityHidden(true)
    }

    private var lensShown: Bool { touch.state.lens != nil && !reduceMotion }
    private var row: CGFloat { max(capsule.width - TabBar.inset * 2, 0) }

    /// Clear glass over the bar, swelling with it, with the glyphs under it drawn on top of the glass. At rest it is
    /// the pill's size on the selected tab and unseen, so it grows out of the pill when pressed and shrinks back into
    /// it on the lift.
    private var lens: some View {
        let width = row / CGFloat(HomeTab.allCases.count) * TabBar.lensScale
        let center = touch.state.lens?.center ?? state.tab.barCenter
        // From the lens's leading edge back to the start of the bar's row of tabs.
        let rowStart = width / 2 - row * center
        return Color.clear
            .frame(width: width, height: TabBar.slot * TabBar.lensScale)
            .overlay(alignment: .leading) {
                TabBar.throughLens(row: row, center: center).offset(x: rowStart)
            }
            .clipShape(.capsule)
            .glassLens(.capsule)
            .scaleEffect(lensShown ? 1 : 1 / TabBar.lensScale)
            .offset(x: TabBar.inset + row * center - width / 2)
            .opacity(lensShown ? 1 : 0)
            .frame(width: capsule.width, height: capsule.height, alignment: .leading)
            .scaleEffect(lensShown ? TabBar.swell : 1, anchor: TabBar.swellAnchor)
    }

    private func follow(_ x: CGFloat) {
        let finger = finger(at: x)
        guard touch.state.lens != nil else {
            press(finger)
            return
        }
        withAnimation(reduceMotion ? Motion.fade() : Motion.track) { touch.send(.moved(finger: finger)) }
    }

    private func press(_ finger: Double) {
        withAnimation(reduceMotion ? Motion.fade() : Motion.spring(Motion.quick)) {
            touch.send(.pressed(finger: finger))
        }
        show(touch.state.lens?.tab)
    }

    /// The tab is shown before the lens settles, so the pill's way to it is animated from where the lens was.
    private func lift() {
        guard let lens = touch.state.lens else { return }
        show(lens.tab)
        withAnimation(reduceMotion ? Motion.fade() : Motion.spring()) { touch.send(.lifted) }
    }

    /// Outside `withAnimation`: a switch animated as a whole would also fade the room and redraw the glass every frame.
    private func show(_ tab: HomeTab?) {
        guard let tab, state.tab != tab else { return }
        state.tab = tab
    }

    /// The touch along the row of tabs, as a fraction of it. The bar swells about `TabBar.swellAnchor` while held, so a
    /// point on the swollen bar is taken back to the bar at rest, and the lens stays under the finger.
    private func finger(at x: CGFloat) -> Double {
        guard row > 0 else { return state.tab.barCenter }
        let anchor = capsule.width * TabBar.swellAnchor.x
        let swell = touch.state.lens == nil || reduceMotion ? 1 : TabBar.swell
        let atRest = anchor + (x - anchor) / swell
        return (atRest - TabBar.inset) / row
    }
}

/// A finger on the bar from the moment it lands. SwiftUI's `DragGesture(minimumDistance: 0)` reports a still finger
/// only when it lifts, and a moving one about 90 ms late, so the lens would rise after the tap it answers. A long press
/// that needs no time and allows any movement begins as the finger lands and follows it to the lift.
private struct BarTouch: UIGestureRecognizerRepresentable {
    let moved: (CGFloat) -> Void
    let lifted: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            moved(context.converter.localLocation.x)
        case .ended, .cancelled, .failed:
            lifted()
        case .possible:
            break
        @unknown default:
            lifted()
        }
    }
}

/// The selection pill glides from tab to tab; under Reduce Motion it fades out of one slot and into the next.
private struct SlidingPill: ViewModifier {
    let tab: HomeTab
    let slides: Bool

    func body(content: Content) -> some View {
        if slides {
            content
        } else {
            content.id(tab).transition(.opacity)
        }
    }
}

// MARK: - Add button

struct AddButton: View {
    let state: HomeState

    private enum Route: Identifiable {
        case moment(UIImage), list(UUID), newList, wish, event, dates

        var id: String {
            switch self {
            case .moment: "moment"
            case .list(let id): "list-\(id)"
            case .newList: "new-list"
            case .wish: "wish"
            case .event: "event"
            case .dates: "dates"
            }
        }
    }

    @State private var route: Route?
    @State private var picking = false
    @State private var pick: PhotosPickerItem?
    @Environment(Hints.self) private var hints

    /// Something was picked from the menu.
    private var adding: Bool { route != nil || picking || state.composingNote != nil }

    /// With a partner, the canvas is named for where the drawing lands.
    private var drawTitle: String {
        state.profile.couple.pair == nil ? "Draw" : DrawingReach.menuTitle(partner: state.partnerWords)
    }

    var body: some View {
        Menu {
            Button { picking = true } label: {
                Label("Moment · +\(EarnAmount.moment)", systemImage: "photo.badge.plus")
            }
            Button { state.drawing = true } label: {
                Label(drawTitle, systemImage: "scribble.variable")
            }
            Button { state.composingNote = .write } label: {
                Label("Note · +\(EarnAmount.note)", systemImage: "note.text")
            }
            Menu {
                ForEach(state.us.lists) { list in
                    Button { route = .list(list.id) } label: { Label(list.title, systemImage: list.icon.symbol) }
                }
                Divider()
                Button { route = .newList } label: { Label("New list", systemImage: "plus") }
            } label: {
                Label("To a list", systemImage: "checklist")
            }
            Divider()
            Button { route = .wish } label: {
                Label("Wish", systemImage: "gift")
            }
            Button { route = .event } label: {
                Label("Event", systemImage: "calendar.badge.plus")
            }
            Button { route = .dates } label: {
                Label("Date", systemImage: "heart.text.square")
            }
        } label: {
            Image(systemName: "plus")
                .ourioScaledFont(size: 24, weight: .semibold)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .foregroundStyle(Ink.heroInk)
                .modifier(PlusLook())
        }
        .accentGlass()
        .accessibilityLabel("Add")
        .hint(AddHint(), arrowEdge: .bottom, target: Circle())
        .onChange(of: adding) { _, adding in
            if adding { hints.done(AddHint()) }
        }
        .photosPicker(isPresented: $picking, selection: $pick, matching: .images)
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                if let image = await item.loadImage(maxPixels: MomentStore.storedPixels) {
                    route = .moment(image)
                }
                pick = nil
            }
        }
        .sheet(item: $route) { route in
            switch route {
            case .moment(let image):
                ComposeSheet(image: image) { caption in
                    withAnimation(Motion.spring(0.4)) { _ = state.journal.addMoment(image, caption: caption, shares: true) }
                }
            case .list(let id): ListScreen(state: state, listID: id, focusesField: true)
            case .newList: NewListSheet(state: state) { self.route = .list($0) }
            case .wish: WishEditor(state: state, existing: nil)
            case .event: EventEditor(state: state, event: UsEvent(title: "", icon: UsGlyph.palette[0], date: .now), isNew: true)
            case .dates: DatesScreen(state: state)
            }
        }
    }
}

/// The "+" disc, 66 pt: from iOS 26 the label is just its symbol, sized so the prominent glass around it comes out
/// at 66; before, the label is the disc that `accentGlass` fills.
private struct PlusLook: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.frame(width: 46, height: 46)
        } else {
            content.frame(width: 66, height: 66)
        }
    }
}
