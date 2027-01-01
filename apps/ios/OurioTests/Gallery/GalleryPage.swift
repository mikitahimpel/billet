import FeatureUs
import Design
import Pet
import RoomInterface
import SwiftUI
import UsInterface
import WidgetUI
import ProfileInterface
@testable import Billet

/// One page per family of design components, each in its usual states. A new public component gets a place on one.
enum GalleryPage: String, CaseIterable, Sendable {
    case buttons
    case labels
    case cards
    case rows
    case status
    case gauges
    case kit
    case mochi
    case mochiAbout = "mochi-about"
    case postage
    case tiles
    case fields
    case grid
    case callout
    case screen
    case streak
    case loading

    @MainActor @ViewBuilder var view: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            switch self {
            case .buttons: Self.buttonsPage
            case .labels: Self.labelsPage
            case .cards: Self.cardsPage
            case .rows: Self.rowsPage
            case .status: Self.statusPage
            case .gauges: Self.gaugesPage
            case .kit: Self.kitPage
            case .mochi: Self.mochiPage
            case .mochiAbout: Self.mochiAboutPage
            case .postage: Self.postagePage
            case .tiles: Self.tilesPage
            case .fields: Self.fieldsPage
            case .grid: Self.gridPage
            case .callout: Self.calloutPage
            case .screen: Self.screenPage
            case .streak: Self.streakPage
            case .loading: Self.loadingPage
            }
        }
        .padding(.horizontal, Space.gutter)
    }

    /// The Us hero: waiting for the partner with its invitation, then paired with no streak, a day that waits for
    /// this phone's part, and a missed day.
    @MainActor @ViewBuilder private static var streakPage: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let day = { (offset: Int) in calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        let hero = { (streak: LoveStreak, together: Int?) in
            StreakHero(
                copy: StreakCopy(streak: streak, on: .now, daysTogether: together, partner: PartnerWords(name: "Alex"), cat: "Mochi"),
                restorable: streak.count, restore: {}, takeTurn: {}
            ) {
                PrimaryButton("Pair with your partner", symbol: "heart.fill") {}
            }
        }
        hero(LoveStreak(), nil)
        hero(LoveStreak(), 128)
        hero(LoveStreak(count: 6, lastDay: day(-1), best: 6, partner: [today]), 128)
        hero(LoveStreak(count: 5, lastDay: day(-2), best: 5), 1204)
    }

    @MainActor @ViewBuilder private static var buttonsPage: some View {
        PrimaryButton("Share with Alex") {}
        PrimaryButton("Pick how you feel") {}.disabled(true)
        SecondaryButton("Place", symbol: "mappin") {}
        SecondaryButton("Skip this one", style: .quiet) {}
        HStack {
            RetryButton {}
            RetryButton(compact: true) {}
        }
        HStack {
            GlassIconButton(symbol: "tray", label: "Inbox", badge: .count(3)) {}
            PriceButton(120, was: 150) {}
        }
        // A header's controls share one glass container, which draws its glass over a badge left inside it.
        GlassGroup {
            HStack(spacing: GlassMetrics.gap) {
                GlassIconButton(symbol: "tray.fill", label: "Inbox", badge: .count(2)) {}
                GlassIconButton(symbol: "bell", label: "Alerts", badge: .dot) {}
                GlassIconButton(symbol: "tray.fill", label: "Inbox", badge: .count(12)) {}
            }
        }
        GlassGroup {
            HStack(spacing: GlassMetrics.gap) {
                GlassMenuButton("Living room") { Button("Bedroom") {} }
                GlassMenuButton("Bedroom", badge: true) { Button("Living room") {} }
            }
        }
        GlassGroup {
            VStack(alignment: .leading, spacing: Space.s) {
                PlaceSwitch("Room", places: [(0, "Living room"), (1, "Bedroom"), (2, "Kitchen")],
                            selection: .constant(0), identifier: "rooms", badge: true)
                PlaceSwitch("Moments", places: [(0, "Photos"), (1, "Board")], selection: .constant(1),
                            identifier: "moments")
            }
        }
        // A panel's buttons over the room (Decorate): the header's glass, its menu, and the honey confirm.
        GlassGroup {
            HStack(spacing: GlassMetrics.gap) {
                GlassPillButton("Store", symbol: "tray.and.arrow.down") {}
                GlassIconMenu(label: "More") { Button("Reset room") {} }
                GlassConfirmButton {}
            }
        }
        ActionRow {
            SecondaryButton("Later", fullWidth: false) {}
            PrimaryButton("Answer now", fullWidth: false) {}
        }
        // The foot of a shop tile in each of its faces; every one is the same height, so a shelf's row stays level.
        HStack(spacing: Space.m) {
            TileButton(.price(90, was: 120), name: "Lamp") {}
            TileButton(.short(missing: 40), name: "Lamp") {}
        }
        HStack(spacing: Space.m) {
            TileButton(.place, name: "Lamp") {}
            TileButton(.inRoom, name: "Lamp") {}
            TileButton(.owned, name: "Lamp") {}
        }
    }

    @MainActor @ViewBuilder private static var labelsPage: some View {
        SectionHeader("Daily deals", symbol: "tag.fill") { Text("New at midnight") }
        FlowRow {
            Chip("Rare", style: .tinted(.teal))
            Chip("−20%", style: .honey)
            Chip("Owned", symbol: "checkmark")
            Chip("For the window", style: .quiet)
            Chip("New", style: .honey)
        }
        HStack {
            FilterChip("Today", isSelected: true) {}
            FilterChip("Cats", isSelected: false) {}
                .firstMoveCue(true)
        }
        HStack(alignment: .top, spacing: Space.s) {
            LaneLabel("S", tint: .honey)
            RankTile("Pizza", emoji: "🍕", tint: .honey)
            RankTile("Breakfast for dinner", emoji: "🥞", tint: .honey, mode: .picked)
            RankTile("Ramen", emoji: "🍜", tint: .honey, mode: .placeholder)
            RankTile("Sushi", emoji: "🍣", mode: .lifted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Space.xs)
        .laneSurface(tint: .honey, highlighted: true)
        EmptyState(symbol: "tray", title: "All quiet", text: "Notes and gifts show up here.")
        ErrorState(text: "Check the connection and try again.") {}
    }

    @MainActor @ViewBuilder private static var cardsPage: some View {
        ModuleCard("Tier lists", status: "Rank twelve things on your own, then compare.", step: "Start", open: {}) {
            RankBoardThumbnail([
                .init("S", tint: .honey, emoji: ["🍕", "🍣"]),
                .init("A", tint: .honeyBright, emoji: ["🌮"]),
                .init("B", tint: .sage, emoji: ["🥗", "🍜"]),
            ])
        }
        Card(warm: true) {
            CardHeader("Anniversary", detail: "In 12 days · Friday 21 November", symbol: "heart.fill")
        }
        Card {
            CardHeader("A weekend away somewhere warm", detail: "3 ideas saved", symbol: "airplane", tint: .teal)
        }
        Card(state: .selected) {
            CardHeader("Friday evening", detail: "Selected", symbol: "checkmark", opens: false)
        }
        Card(state: .disabled) {
            Text("Booked by someone else").font(.ourioHeadline).foregroundStyle(Ink.disabledText)
        }
        ContentCard("Weekend in Lisbon", subtitle: "Saved by both of you", chip: Chip("Plan", style: .honey)) {
            SecondaryButton("Edit", fullWidth: false) {}
            PrimaryButton("Book it", fullWidth: false) {}
        }
        Card {
            CardActions {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cosy corner").font(.ourioHeadline).foregroundStyle(Ink.text)
                    Text("A seat, a lamp and a rug").font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                }
            } trail: {
                PriceButton(240, was: 300) {}
            }
        }
    }

    @MainActor @ViewBuilder private static var rowsPage: some View {
        GroupedSection(header: "Settings", footer: "Haptics are only on this phone.") {
            Row("Profile", detail: "Mikita", symbol: "person.fill") { RowChevron() }
            ToggleRow("Haptics", symbol: "hand.tap.fill", tint: .blushPink, isOn: .constant(true))
            Row("Erase all data", symbol: "trash.fill", destructive: true)
        }
        GroupedSection(header: "Labs") {
            PickerRow("Window view", symbol: "window.casement", selection: .constant("Desk with Mochi")) {
                Text("Desk with Mochi").tag("Desk with Mochi")
                Text("Suburbia").tag("Suburbia")
            }
            PickerRow("Room lighting", symbol: "lightbulb.fill", selection: .constant("Follow the test")) {
                Text("Follow the test").tag("Follow the test")
            }
            PickerRow("Cat pronouns", symbol: "pawprint.fill", selection: .constant("They / them")) {
                Text("They / them").tag("They / them")
            }
            Row("Show hints again on the next launch", symbol: "lightbulb.fill") { RowChevron() }
            ToggleRow("Streak at risk reminders", isOn: .constant(false))
        }
    }

    /// The ring round an avatar, the bars, a raised tile beside one with a note, and a day's strip.
    /// The one-system kit: a well, a hairline, a progress bar and the round control, on a card.
    @MainActor @ViewBuilder private static var kitPage: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.m) {
                Text("A well in a card").font(.ourioHeadline).foregroundStyle(Ink.text)
                Text("Pressed in, with a hairline of shade on its upper edge.")
                    .font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                Color.clear.frame(height: Size.control).frame(maxWidth: .infinity).wellSurface()
                Hairline()
                ProgressBar(value: 0)
                ProgressBar(value: 3, total: 8)
                ProgressBar(value: 1, tint: .blushPink)
            }
        }
        Card {
            HStack(spacing: Space.m) {
                RoundButton(symbol: "plus", label: "Add", style: .honey) {}
                RoundButton(symbol: "arrow.uturn.backward", label: "Undo") {}
                RoundButton(symbol: "checkmark", label: "Added") {}.disabled(true)
            }
        }
    }

    /// Content that hasn't arrived, at the size of what it becomes: a row with last launch's words, then each
    /// `Placeholder` shape.
    @MainActor @ViewBuilder private static var loadingPage: some View {
        GroupedSection(header: "Partner") {
            Row("Alex", detail: "Paired since March", symbol: "heart.fill")
        }
        .loadingPlaceholder()
        Placeholder(.lines(3))
        Placeholder(.rows(2, header: "Recently"))
        Placeholder(.block(aspect: 3))
    }

    @MainActor @ViewBuilder private static var gaugesPage: some View {
        HStack(spacing: Space.l) {
            Circle().fill(Ink.surfaceRaised)
                .frame(width: Size.button + Space.m, height: Size.button + Space.m)
                .overlay {
                    SegmentedRing([
                        .init(value: 0.3, tint: .honey), .init(value: 0.9, tint: .lilac),
                        .init(value: 0.75, tint: .blushPink), .init(value: 0.55, tint: .sage),
                    ])
                }
            VStack(spacing: Space.s) {
                MeterBar(value: 0.4)
                MeterBar(value: 0.02, tint: .lilac)
                MeterBar(value: 1, tint: .sage)
            }
        }
        ItemGrid {
            GaugeTile("Full", state: "Hungry", hint: "Would love a meal", value: 0.3, symbol: "fork.knife",
                      emphasis: .raised, action: "Feed") {}
            GaugeTile("Rested", state: "Wide awake", hint: "Fine for today", value: 0.9, symbol: "moon.zzz.fill",
                      tint: .lilac, note: "Naps on her own")
        }
        MomentStrip([
            StripMoment(id: "1", symbol: "moon.zzz.fill", tint: .lilac, title: "Slept", time: "till 7:00"),
            StripMoment(id: "2", symbol: "fork.knife", tint: .honey, title: "Ate", time: "8:12"),
            StripMoment(id: "3", symbol: "heart.fill", tint: .blushPink, title: "Cuddles", time: "12:40"),
        ])
    }

    /// The top of Mochi's sheet with a fixed cat: her hero and her day. Her needs are the `gauges` page's tiles; the
    /// whole sheet at the largest text size is taller than a drawing can be.
    @MainActor @ViewBuilder private static var mochiPage: some View {
        MochiHero(mood: fixedCat.needs?.moodLine(name: "Mochi") ?? "", level: 2, progress: 0.4, days: 2) {
            PetPortrait(coat: .grey, size: 88)
        }
        MochiDay(name: "Mochi", pronouns: .she, doing: fixedCat.doing, moments: fixedCat.about?.day ?? [], zone: .gmt,
                 locale: Locale(identifier: "en_GB"))
    }

    @MainActor @ViewBuilder private static var mochiAboutPage: some View {
        if let about = fixedCat.about { MochiNature(about: about, pronouns: .she) }
    }

    private static let fixedCat: CatStatus = {
        // 04:00 UTC on 10 November 2026, the start of her day.
        let dawn = 1_794_283_200.0
        func hour(_ hour: Double) -> Double { dawn + (hour - 4) * 3600 }
        return CatStatus(
            needs: PetNeeds(full: 0.3, rested: 0.9, loved: 0.75, playful: 0.55), mind: .exploring,
            about: CatAbout(
                temperament: .explorer, personality: CatTemperament.explorer.archetype, favourite: .window,
                day: [
                    CatDayMoment(kind: .slept, at: hour(4), until: hour(7), exact: false),
                    CatDayMoment(kind: .ate, at: hour(8.2), exact: true),
                    CatDayMoment(kind: .napped, at: hour(14), until: hour(16), exact: false),
                    CatDayMoment(kind: .playedTogether, at: hour(18.1), exact: true),
                ]))
    }()

    /// A raised row and a quiet one, a row with a note, and the badge on a round control.
    @MainActor @ViewBuilder private static var statusPage: some View {
        GroupedSection(inset: StatusRow.inset) {
            StatusRow("Water", state: "Thirsty", symbol: "drop.fill", emphasis: .raised, action: "Water") {}
            StatusRow("Light", state: "Plenty", symbol: "sun.max.fill", note: "Moves on its own")
            StatusRow("Love", state: "Wants a hug", symbol: "heart.fill", tint: .blushPink, emphasis: .raised,
                      action: "Hug") {}
            StatusRow("Food", state: "Well fed", symbol: "fork.knife", action: "Feed") {}
        }
        HStack(spacing: Space.xl) {
            GlassIconButton(symbol: "leaf.fill", label: "Plant") {}
                .overlay(alignment: .topTrailing) { SymbolBadge(symbol: "drop.fill") }
            GlassIconButton(symbol: "person.fill", label: "Alex") {}
                .overlay(alignment: .topTrailing) { SymbolBadge(symbol: "heart.fill", tint: .blushPink) }
        }
        // Glass controls sit in chrome, which caps its text size as the app's header does.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Every stamp pinned in a row, the sizes, rare foil and a postmark, beside the seals of the same family.
    @MainActor @ViewBuilder private static var postagePage: some View {
        HStack(spacing: Space.m) {
            ForEach(StampArt.allCases, id: \.self) { PostageStamp($0, pinned: true) }
        }
        HStack(alignment: .bottom, spacing: Space.l) {
            PostageStamp(.paw, size: .small)
            PostageStamp(.moon, rare: true, pinned: true)
            PostageStamp(.heart, size: .large, postmark: Date(timeIntervalSince1970: 1_762_776_000), pinned: true)
            PostageStamp(.bloom, size: .large, rare: true, pinned: true)
        }
        HStack(spacing: Space.m) {
            ForEach(SealArt.allCases, id: \.self) { WaxSeal($0, size: 36) }
        }
    }

    /// A screen's few big actions, a ring toward a goal, and two posters of a shelf side by side.
    @MainActor @ViewBuilder private static var tilesPage: some View {
        ActionTiles([
            ActionTile("Dates", status: "3 matches", symbol: "heart.fill", tint: .blushPink) {},
            ActionTile("Wishes", status: "5 wishes", symbol: "gift.fill", tint: .honey) {},
            ActionTile("Calendar", status: "In 12 days", symbol: "calendar", tint: .teal) {},
        ])
        // Side by side while they fit, stacked at accessibility sizes as the Us screen does.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.l) { rings }
            VStack(alignment: .leading, spacing: Space.l) { rings }
        }
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Space.m) { posters }
            VStack(spacing: Space.m) { posters }
        }
    }

    @MainActor @ViewBuilder private static var rings: some View {
        ProgressRing(value: 0) { Text("0").font(.ourioTitle) }
        ProgressRing(value: 5.0 / 7) { Text("5").font(.ourioTitle) }
    }

    @MainActor @ViewBuilder private static var posters: some View {
        PosterCard("Who knows who", status: "Your turn", emphasis: true, action: {}) {
            GamePoster(game: .whoKnows, coat: CatCoat.grey.rawValue, thumbnail: { Thumbnails.image($0, maxPixels: $1) })
        }
        .frame(minWidth: 150)
        PosterCard("Draw & guess", status: "Played yesterday", action: {}) {
            GamePoster(game: .drawGuess, coat: CatCoat.grey.rawValue, thumbnail: { Thumbnails.image($0, maxPixels: $1) })
        }
        .frame(minWidth: 150)
    }

    @MainActor @ViewBuilder private static var fieldsPage: some View {
        Field("A few words (optional)", text: .constant(""), axis: .vertical, lines: 1...3)
        FormField("Name", placeholder: "Your name", text: .constant("Mikita"), footer: "Your partner sees it.")
        HStack {
            LimitCounter(count: 12, limit: 40)
            LimitCounter(count: 34, limit: 40)
            LimitCounter(count: 40, limit: 40)
        }
        FormField("Invite code", placeholder: "Code", text: .constant("K7QM"), error: "That code isn't working.")
        AddField("Add something to buy", text: .constant("Oat milk"), label: "Add Oat milk") {}
        ScalePicker("A quiet night in", points: 5, low: "Not much", high: "Very much", value: 2) { _ in }
    }

    @MainActor @ViewBuilder private static var gridPage: some View {
        ItemGrid {
            ForEach(["Cat tower", "Window seat with a long name", "Lamp"], id: \.self) { name in
                ItemCard(name, tag: ItemTag("Legendary", color: Ink.rarityLegendary.tint), open: {}) {
                    Ink.surfaceRaised.corners(.inner)
                } leadingBadge: {
                    EmptyView()
                } trailingBadge: {
                    Chip("−20%", style: .honey)
                } footer: {
                    PriceButton(120, was: 150) {}
                }
            }
        }
    }

    @MainActor @ViewBuilder private static var calloutPage: some View {
        Callout(symbol: "hand.wave.fill", title: "Say hi to Mochi", message: "Tap her in the room to pet her.",
                close: {})
            .calloutBubble(pointer: CalloutPointer(edge: .bottom, position: 0.3))
    }

    /// The bottom slot of `Screen`: the primary last, the secondary over it.
    @MainActor @ViewBuilder private static var screenPage: some View {
        Color.clear
            .frame(height: Size.button * 3)
            .bottomActions {
                PrimaryButton("Continue") {}
            } secondary: {
                SecondaryButton("Skip for now") {}
            }
    }
}
