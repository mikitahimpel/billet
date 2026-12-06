#if DEBUG || LABS_YES
import Design
import FeatureShop
import MomentsInterface
import Pet
import ProfileInterface
import RoomInterface
import SwiftUI
import UsInterface
import WidgetBridge
import WidgetInterface
import WidgetUI

/// Settings → Labs: tools and switches for the people building Ourio, in groups. A Release build has none of it.
struct LabsSections: View {
    let state: HomeState
    let session: ServerSession?

    @AppStorage(AppSettings.brainCardKey) private var brainCard = false
    @AppStorage(AppSettings.catBrainKey) private var catBrain = true
    @AppStorage(AppSettings.followMochiKey) private var followMochi = false
    @AppStorage(AppSettings.softSwapKey) private var softSwap = false
    @AppStorage(AppSettings.livelyCatKey) private var livelyCat = false
    @AppStorage(AppSettings.quietRoomKey) private var quietRoom = QuietChrome.dim
    @AppStorage(Hints.showAllKey) private var showAllHints = false
    @AppStorage(BakedShell.labsKey) private var roomShellLabs = ""
    @AppStorage(ComposerStyle.key) private var composerStyle = ComposerStyle.standard
    @AppStorage(Look.key) private var look = Look.classic
    @AppStorage(WindowChoice.key) private var windowView = WindowChoice.defaultChoice
    @AppStorage(WindowChoice.weatherKey) private var windowWeather = ViewWeather.clear
    @AppStorage(StoryClock.labsAheadKey) private var storyAhead = false
    @AppStorage(AppSettings.puzzlesLabsKey) private var puzzles = true
    @AppStorage(AppSettings.gamesInRoomKey) private var gamesInRoom = PlayPlace.startsOn
    @Environment(PerfLab.self) private var perfLab: PerfLab?
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var demoBusy = false
    @State private var demoFailed = false

    var body: some View {
        GroupedSection(header: "Labs · Look",
                       footer: "Look is the app's colours and faces, from the next launch. Composer style is how a new note "
                           + "looks. Quiet room dims or hides the controls over the room after a few seconds without a touch. "
                           + "Style is the gallery of every colour, font and component.") {
            PickerRow("Look", symbol: "moon.stars.fill", tint: UsTint.honey.color, selection: $look) {
                ForEach(Look.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            PickerRow("Composer style", symbol: "square.and.pencil", tint: UsTint.sun.color,
                      selection: $composerStyle) {
                ForEach(ComposerStyle.allCases) { Text($0.title).tag($0) }
            }
            PickerRow("Quiet room", symbol: "moon.zzz.fill", tint: UsTint.lilac.color, selection: $quietRoom) {
                ForEach(QuietChrome.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            NavigationLink { StyleGallery() } label: {
                Row("Style", symbol: "paintpalette.fill", tint: UsTint.sun.color) { RowChevron() }
            }
            .buttonStyle(PressScaleStyle())
        }

        GroupedSection(header: "Labs · Window view",
                       footer: "What the bedroom's window looks out on. Suburbia follows the time of day. A release build "
                           + "always shows Suburbia in clear weather.") {
            PickerRow("View", symbol: "window.horizontal", tint: UsTint.sky.color, selection: $windowView) {
                ForEach(WindowChoice.allCases) { Text($0.title).tag($0) }
            }
            if windowView == .suburbia {
                PickerRow("Weather", symbol: "cloud.rain.fill", tint: UsTint.sky.color, selection: $windowWeather) {
                    ForEach(ViewWeather.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
        }

        GroupedSection(header: "Labs · Rooms",
                       footer: "Rooms shows the living room, the bedroom or both on this phone, whatever the test gave your "
                           + "pair. Room shell builds the walls and floor live or loads them baked, from the next launch.") {
            PickerRow("Rooms", symbol: "square.split.2x1", tint: UsTint.lilac.color, selection: roomsOverride) {
                Text("Follow the test").tag(RoomsVariant?.none)
                ForEach(RoomsVariant.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
            PickerRow("Room shell", symbol: "cube.fill", tint: UsTint.honey.color, selection: roomShellOverride) {
                Text("Follow the test").tag(RoomShell?.none)
                Text("Live").tag(Optional(RoomShell.live))
                Text("Baked").tag(Optional(RoomShell.baked))
            }
            Button {
                state.showcaseRequested = true
                state.showsProfile = false
            } label: {
                Row("Play all animations", symbol: "play.fill", tint: UsTint.sage.color) { RowChevron() }
            }
            .buttonStyle(PressScaleStyle())
        }

        GroupedSection(header: "Labs · Modes",
                       footer: "Turns a game mode on or off on this phone, whatever the server gave your pair; in a Labs "
                           + "TestFlight build every mode starts on. Hide & seek "
                           + "and Tricks are in the care sheet (tap the cat on Home), the mystery is a card on the Board. "
                           + "With a demo partner, the partner plays along. Next clue at once opens each clue of the "
                           + "mystery without waiting for the next day.") {
            ForEach(GameMode.allCases, id: \.self) { mode in
                PickerRow(mode.labsTitle, symbol: mode.labsSymbol, tint: mode.labsTint, selection: modeOverride(mode)) {
                    Text(RoomsChoice.modesStartOn ? "Start on" : "Follow the server").tag(Bool?.none)
                    Text("On").tag(Optional(true))
                    Text("Off").tag(Optional(false))
                }
                .accessibilityIdentifier("labsMode-\(mode.rawValue)")
            }
            ToggleRow("Next clue at once", symbol: "forward.fill", tint: UsTint.sage.color, isOn: $storyAhead)
        }

        GroupedSection(header: "Labs · Games",
                       footer: "Prototypes for two on one phone. Night raid: one hides the treat jar and sets "
                           + "defences on your own living room, the other steers the cat at it. Fold and draw: one "
                           + "draws the top of a creature, the other the bottom, seeing only the fold. Pack for two: "
                           + "one suitcase, three things each, and only the names of the other's. Puzzles shows Sudoku "
                           + "for two and A way up on the Us tab whatever the test says. Games in the room (on from the start "
                           + "in a Labs TestFlight build) makes the Living "
                           + "room's dresser the place your games live: a tap opens them, and it glows softly when "
                           + "your partner has made a move you have not seen.") {
            ToggleRow("Puzzles", symbol: "square.grid.3x3.fill", tint: UsTint.honey.color, isOn: $puzzles)
                .accessibilityIdentifier("labsPuzzles")
            ToggleRow("Games in the room", symbol: "lamp.table.fill", tint: UsTint.sun.color, isOn: $gamesInRoom)
                .accessibilityIdentifier("labsGamesInRoom")
            NavigationLink {
                RaidScreen(layout: state.decor.state.layout, cat: CatProfile.name())
            } label: {
                Row("Night raid", symbol: "moon.stars.fill", tint: UsTint.lilac.color) { RowChevron() }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("labsNightRaid")
            NavigationLink {
                FoldScreen(cat: CatProfile.name())
            } label: {
                Row("Fold and draw", symbol: "scribble.variable", tint: UsTint.coral.color) { RowChevron() }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("labsFold")
            NavigationLink {
                PackScreen(cat: CatProfile.name(), seed: UInt64(Date.now.timeIntervalSinceReferenceDate))
            } label: {
                Row("Pack for two", symbol: "suitcase.fill", tint: UsTint.honey.color) { RowChevron() }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("labsPack")
        }

        GroupedSection(header: "Labs · Cat",
                       footer: state.pronouns.say(.brainFooter(name: CatProfile.name()))) {
            ToggleRow("Cat brain", symbol: "brain", tint: UsTint.lilac.color, isOn: $catBrain)
            ToggleRow("Cat brain card", symbol: "brain.head.profile", tint: UsTint.lilac.color, isOn: $brainCard)
            ToggleRow("Follow Mochi", symbol: "camera.viewfinder", tint: UsTint.sky.color, isOn: $followMochi)
            ToggleRow("Soft sit and stand", symbol: "circle.lefthalf.filled", tint: UsTint.honey.color, isOn: $softSwap)
            ToggleRow("Lively cat", symbol: "eye", tint: UsTint.sage.color, isOn: $livelyCat)
        }

        if let perfLab {
            GroupedSection(header: "Labs · Performance",
                           footer: "Switches suspects off while the app runs, forces a quality tier and reads out the frame "
                               + "meter and the room stats.") {
                NavigationLink { PerfLabPage(lab: perfLab) } label: {
                    Row("Performance", symbol: "speedometer", tint: UsTint.sage.color) { RowChevron() }
                }
                .buttonStyle(PressScaleStyle())
            }
        }

        GroupedSection(header: "Labs · Test tools",
                       footer: testToolsFooter) {
            ToggleRow("Show all hints now", symbol: "lightbulb.max.fill", tint: UsTint.sun.color,
                      isOn: $showAllHints)
            DiagnosticsRow()
            if let session {
                LabsCoinsRows(shop: state.shop, purchases: session.purchases)
                if let plus {
                    LabsPlusRows(plus: plus, purchases: session.purchases)
                }
                if let demo = session.demoPartner {
                    Button { Task { await switchDemoPartner(session, paired: demo) } } label: {
                        Row(demo ? "Remove demo partner" : "Pair with a demo partner",
                            symbol: "person.2.wave.2.fill", tint: UsTint.blush.color) {
                            if demoBusy { ProgressView() }
                        }
                    }
                    .buttonStyle(PressScaleStyle())
                    .disabled(demoBusy || (!demo && session.isPaired))
                }
            }
        }
    }

    private var testToolsFooter: String {
        var text = "All hints show at once from the next launch. Diagnostics are the crash, hang and slow-launch "
            + "reports the system kept for this build, at the latest a day after. Coins come from the dev server's "
            + "mock store, into the pair's wallet. Ourio Plus comes from the same store, for this account: a year "
            + "brings a parcel at once, the free week none until the next payment, and ending it keeps everything chosen or placed."
        if let session, let demo = session.demoPartner { text += " " + demoFooter(paired: demo, hasPartner: session.isPaired) }
        return text
    }

    private func switchDemoPartner(_ session: ServerSession, paired: Bool) async {
        demoBusy = true
        defer { demoBusy = false }
        do {
            if paired { try await session.removeDemoPartner() } else { try await session.pairWithDemoPartner() }
            demoFailed = false
        } catch {
            demoFailed = true
        }
    }

    private func demoFooter(paired: Bool, hasPartner: Bool) -> String {
        if demoFailed { return "The dev server didn't answer. Try again in a moment." }
        if !paired, hasPartner { return "The demo partner needs an account without a partner." }
        return "The demo partner plays your partner, so you can try Ourio alone."
    }

    private var roomShellOverride: Binding<RoomShell?> {
        Binding(
            get: { RoomShell(remoteVariant: roomShellLabs) },
            set: { roomShellLabs = $0?.remoteVariant ?? "" })
    }

    private func modeOverride(_ mode: GameMode) -> Binding<Bool?> {
        Binding(get: { state.rooms.labsModes[mode] }, set: { state.rooms.labsModes[mode] = $0 })
    }

    private var roomsOverride: Binding<RoomsVariant?> {
        Binding(get: { state.rooms.labs }, set: { state.rooms.labs = $0 })
    }
}
private extension GameMode {
    var labsTitle: String {
        switch self {
        case .mischief: "Hide & seek"
        case .story: "Mystery"
        case .catSchool: "Tricks"
        }
    }

    var labsSymbol: String {
        switch self {
        case .mischief: "sparkle.magnifyingglass"
        case .story: "magnifyingglass.circle.fill"
        case .catSchool: "graduationcap.fill"
        }
    }

    var labsTint: Color {
        switch self {
        case .mischief: UsTint.coral.color
        case .story: UsTint.sky.color
        case .catSchool: UsTint.honey.color
        }
    }
}
#endif

#if DEBUG || LABS_YES
/// Shares MetricKit's reports from Documents/Diagnostics (`DiagnosticsRecorder`), newest first.
private struct DiagnosticsRow: View {
    /// Read once when Settings builds the row: a change after it appears would lay the whole page out again.
    private let files = DiagnosticsRecorder().files()

    var body: some View {
        Group {
            if files.isEmpty {
                Row("No diagnostics yet", symbol: "stethoscope", tint: UsTint.sky.color)
            } else {
                ShareLink(items: files) {
                    Row("Share diagnostics", detail: "\(files.count) from MetricKit", symbol: "stethoscope",
                        tint: UsTint.sky.color)
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }
}
#endif
