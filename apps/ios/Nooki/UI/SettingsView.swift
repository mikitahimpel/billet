import FeatureOnboarding
import FeatureShop
import MomentsInterface
import WidgetInterface
import WidgetUI
import Persistence
import Pet
import ProfileInterface
import RoomInterface
import StoreKit
import SwiftUI
import Design
import UsInterface
import WhatsNewInterface
import FeatureWhatsNew
import WidgetBridge

/// The account is anonymous and needs no sign-in (see `AccountRow`). Labs shows only in a debug or Labs build.
struct SettingsView: View {
    let state: HomeState
    var erase: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ServerSession.self) private var session: ServerSession?
    @Environment(\.requestReview) private var requestReview
    @AppStorage(AppSettings.hapticsKey) private var haptics = true
    @AppStorage(AppSettings.streakNudgeKey, store: StreakNudge.settings) private var streakNudge = true
    @AppStorage(AppSettings.catNudgesKey, store: StreakNudge.settings) private var catNudges = true
    @AppStorage(Hints.resetKey) private var hintsReset = false
    @State private var confirmingErase = false
    @State private var showsPlus = false
    @Environment(PlusModel.self) private var plus: PlusModel?
    @Environment(ClaimModel.self) private var claim: ClaimModel?
    @State private var showsClaim = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "–") (\(info?["CFBundleVersion"] as? String ?? "–"))"
    }

    private var remindersFooter: String {
        guard session != nil else { return "One note at 8 pm on a day your love streak would go out at midnight." }
        return "Streak at risk: one note at 8 pm on a day your love streak would go out at midnight."
            + " Cat nudges: \(CatProfile.name()) sends a gentle note when your partner has been around and "
            + "you haven't, at most a couple a week, never at night."
    }

    @ViewBuilder private var portrait: some View {
        if let image = state.thumbnail("Hero-\(state.coatName)", 512) {
            Image(uiImage: image).resizable()
        }
    }

    var body: some View {
        Page {
            GroupedSection(header: "General",
                         footer: "Haptics: small taps when you pet \(CatProfile.name()), buy something or add a wish. Pronouns: how Ourio talks about \(CatProfile.name()).") {
                ToggleRow("Haptics", symbol: "hand.tap.fill", tint: UsTint.lilac.color, isOn: $haptics)
                PickerRow("Pronouns", symbol: "pawprint.fill", tint: UsTint.sun.color,
                          selection: Binding(get: { state.pronouns }, set: { state.choosePronouns($0) })) {
                    ForEach(CatPronouns.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }

            GroupedSection(header: "Hints",
                         footer: hintsReset
                             ? "The hints start over the next time you open Ourio."
                             : "Shows the tips again, one at a time, from the next launch.") {
                Button { hintsReset = true } label: {
                    Row("Show hints again", symbol: "lightbulb.fill", tint: UsTint.sun.color) {
                        if hintsReset {
                            Image(systemName: "checkmark")
                                .font(.ourioCallout.weight(.semibold))
                                .foregroundStyle(Ink.accentText)
                        }
                    }
                }
                .buttonStyle(PressScaleStyle())
                .disabled(hintsReset)
            }

            GroupedSection(header: "Widgets",
                           footer: "\(CatProfile.name()), your days together, your partner and more, for the Home Screen and the Lock Screen.") {
                NavigationLink { WidgetsGalleryView() } label: {
                    Row("Widget gallery", symbol: "rectangle.on.rectangle", tint: UsTint.honey.color) { RowChevron() }
                }
                .buttonStyle(PressScaleStyle())
            }

            if let plus, plus.entry != .hidden {
                GroupedSection(header: "Ourio Plus") {
                    PlusRow(entry: plus.entry) { showsPlus = true }
                }
                .sheet(isPresented: $showsPlus) {
                    PlusSheet(
                        model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
                        placement: .settings)
                }
            }

            if let claim, claim.state.isOffered {
                GroupedSection {
                    Button { showsClaim = true } label: {
                        Row("Have a code?", symbol: "ticket.fill", tint: UsTint.honey.color) { RowChevron() }
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("settings.claim")
                }
                .sheet(isPresented: $showsClaim) { ClaimSheet(model: claim) }
            }

            GroupedSection(header: "Reminders", footer: remindersFooter) {
                ToggleRow("Streak at risk", symbol: "flame.fill", tint: UsTint.coral.color, isOn: $streakNudge)
                if session != nil {
                    ToggleRow("Cat nudges", symbol: "pawprint.fill", tint: UsTint.honey.color, isOn: $catNudges)
                        .accessibilityIdentifier("settings.catNudges")
                }
            }
            .onChange(of: catNudges) {
                guard let session else { return }
                Task { await session.catNudges.changed() }
            }

            if let session {
                GroupedSection(header: "Account") {
                    AccountRow(state: session.signIn.state, linked: session.appleLink.state == .linked, retry: session.signIn.retry)
                }
                AppleAccountSection(model: session.appleLink)
                DeliveryHealthSection()
                PartnerAndAccountSections(
                    session: session,
                    stakes: PairStakes(partner: state.profile.couple.knownName(of: state.profile.couple.other),
                                       cat: state.petName, coins: state.shop.coins,
                                       streakDays: state.streak.streak.count),
                    pastPairs: PastPairs(directory: AppGroup.container), erase: erase)
            } else {
                DeliveryHealthSection()
            }

            GroupedSection(header: "Support") {
                Button { requestReview() } label: {
                    Row("Rate Ourio", symbol: "star.fill", tint: UsTint.sun.color) { RowChevron() }
                }
                .buttonStyle(PressScaleStyle())
            }

            GroupedSection(header: "Privacy",
                         footer: session == nil
                             ? "Ourio has no account and sends nothing anywhere: your profile, moments, lists and dates "
                               + "are saved only on this phone."
                             : "Your profile, moments, lists and dates are saved only on this phone. Ourio signs in "
                               + "with an anonymous key kept in your iCloud Keychain, without your name or email.") {
                Row("Stays on this iPhone", symbol: "lock.fill", tint: UsTint.sage.color)
                Button(role: .destructive) { confirmingErase = true } label: {
                    Row("Erase all data", symbol: "trash.fill", tint: UsTint.coral.color, destructive: true)
                }
                .buttonStyle(PressScaleStyle())
            }

            // Labs is compiled into Debug, and into Release only with BILLET_LABS=YES (project.yml), so the binary that
            // goes to App Review and the App Store does not have it.
            #if DEBUG || LABS_YES
            LabsSections(state: state, session: session)
            #endif

            GroupedSection(footer: nil) {
                if let release = AppVersion.bundle.flatMap(WhatsNewCatalog.latest(upTo:)) {
                    NavigationLink {
                        WhatsNewPage(release: release) { portrait }
                    } label: {
                        Row("What's new", symbol: "newspaper.fill", tint: UsTint.sage.color) { RowChevron() }
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("settings.whats-new")
                }
                NavigationLink { DataCreditsView() } label: {
                    Row("Data and credits", symbol: "film.fill", tint: UsTint.coral.color) { RowChevron() }
                }
                .buttonStyle(PressScaleStyle())
                Row("Version", symbol: "info.circle.fill", tint: UsTint.honey.color) {
                    Text(version)
                        .font(.ourioCallout.monospacedDigit())
                        .foregroundStyle(Ink.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }

            Text("Made with love by Jutsu Studio")
                .font(.ourioCaption)
                .foregroundStyle(Ink.textTertiary)
                .frame(maxWidth: .infinity)
        }
        .task { await session?.checkDemoPartner() }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Erase all data?", isPresented: $confirmingErase, titleVisibility: .visible) {
            Button("Erase all data", role: .destructive) {
                dismiss()
                erase()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your profile, photos, moments, lists, wishes and dates will be deleted from this phone. "
                 + "This can't be undone.")
        }
    }
}

private struct AccountRow: View {
    let state: AnonymousSignInMachine.State
    let linked: Bool
    let retry: () -> Void

    var body: some View {
        Row(title, detail: detail, symbol: symbol, tint: tint.color) {
            if case .failed = state {
                RetryButton(compact: true, action: retry)
                    .fixedSize()
            } else if case .signingIn = state {
                ProgressView()
            }
        }
    }

    private var title: String {
        switch state {
        case .idle, .signingIn: "Connecting…"
        case .signedIn: "Connected"
        case .failed: "Not connected"
        }
    }

    private var detail: String? {
        switch state {
        case .idle, .signingIn: nil
        case .signedIn: linked ? "Signed in with Apple" : "Anonymous account, no email needed"
        case .failed(let failure, _):
            switch failure {
            case .storage: "This iPhone couldn't save the account"
            case .appleRefused, .rejected, .unavailable, .appleIdInUse: "The server couldn't be reached"
            }
        }
    }

    private var symbol: String {
        switch state {
        case .idle, .signingIn: "icloud"
        case .signedIn: "checkmark.icloud.fill"
        case .failed: "exclamationmark.icloud.fill"
        }
    }

    private var tint: UsTint {
        switch state {
        case .idle, .signingIn: .lilac
        case .signedIn: .sage
        case .failed: .coral
        }
    }
}

/// Where the To watch list's posters, details and streaming services come from, as TMDB's and JustWatch's terms ask,
/// and the Places to go list's flags (MIT, which asks for its notice) and map. A pair gets its titles from TMDB or
/// Wikidata as the server decides, so both are credited until TMDB is retired (docs/titles-source.md).
private struct DataCreditsView: View {
    var body: some View {
        Page {
            GroupedSection(header: "Wikidata",
                           footer: "Film and show titles, years and genres from Wikidata, under CC0.") {
                Link(destination: URL(string: "https://www.wikidata.org")!) {
                    Row("Wikidata", symbol: "books.vertical.fill", tint: UsTint.lilac.color) { RowChevron() }
                }
            }
            GroupedSection(header: "TMDB",
                         footer: "This product uses the TMDB API but is not endorsed or certified by TMDB.") {
                Link(destination: URL(string: "https://www.themoviedb.org")!) {
                    Row("The Movie Database", symbol: "film.stack.fill", tint: UsTint.sky.color) { RowChevron() }
                }
            }
            GroupedSection(header: "JustWatch",
                         footer: "Where to watch comes from JustWatch, through TMDB.") {
                Link(destination: URL(string: "https://www.justwatch.com")!) {
                    Row("Streaming data by JustWatch", symbol: "play.tv.fill", tint: UsTint.sun.color) {
                        RowChevron()
                    }
                }
            }
            GroupedSection(header: "Map", footer: "The world map is Natural Earth's, in the public domain.") {
                Link(destination: URL(string: "https://www.naturalearthdata.com")!) {
                    Row("Natural Earth", symbol: "globe.europe.africa.fill", tint: UsTint.sage.color) { RowChevron() }
                }
            }
        }
        .navigationTitle("Data and credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}
