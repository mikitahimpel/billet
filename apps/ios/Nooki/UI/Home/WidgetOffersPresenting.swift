import Design
import DrawInterface
import FeatureOnboarding
import FeatureWidgetOffers
import MomentsInterface
import ProfileInterface
import SwiftUI
import WidgetOffersInterface
import Wire

/// Once Home has settled after coming to the front, asks the widget offers whether this open has one, and puts up
/// the how-to when its card asks for it (docs/widgets.md). The card itself is drawn with Home's other cards.
struct WidgetOffersPresenting: ViewModifier {
    let store: WidgetOfferStore?
    /// The splash has lifted and onboarding is done.
    let homeShown: Bool
    let paired: Bool
    /// The facts Home has: the notes on this phone and who is reading.
    let notes: NoteStore
    let viewer: String
    let partner: PartnerWords
    @Binding var slot: HomeOfferSlot
    /// Another card is on Home already (a Plus card).
    let otherCard: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.haptics) private var haptics

    /// Long enough for the partner's news to arrive over the socket and for a sheet the open brings by itself
    /// (What's new, a deep link) to get there first.
    private static let settle = Duration.seconds(3)
    /// How often a covered Home is looked at again.
    private static let recheck = Duration.seconds(1)

    func body(content: Content) -> some View {
        content
            .task(id: Watch(watching: isWatching, homeShown: homeShown, paired: paired,
                            active: scenePhase == .active)) {
                await offerOnceSettled()
            }
            .sheet(isPresented: howToShown) {
                if let shown = store?.state.howTo {
                    WidgetHowToSheet(copy: WidgetOfferCopy(shown, partner: partner), close: closeHowTo) {
                        WidgetOfferPreview(shown: shown, content: PartnerNewsOnPhone.content(notes: notes, viewer: viewer))
                    }
                }
            }
    }

    private var isWatching: Bool {
        guard case .watching = store?.state else { return false }
        return true
    }

    /// "Got it" plays its own confirm; the bar's close and a swipe down come through the binding.
    private var howToShown: Binding<Bool> {
        Binding(
            get: { store?.state.howTo != nil },
            set: { shown in
                guard !shown, store?.state.howTo != nil else { return }
                haptics.play(.selection)
                store?.send(.howToClosed)
            })
    }

    private func closeHowTo() {
        store?.send(.howToClosed)
    }

    private func offerOnceSettled() async {
        guard let store, isWatching, homeShown, paired, scenePhase == .active else { return }
        guard (try? await Task.sleep(for: Self.settle)) != nil else { return }
        while Hints.keyWindowIsPresenting() {
            guard (try? await Task.sleep(for: Self.recheck)) != nil else { return }
        }
        let moment = WidgetOfferMoment(
            paired: paired, widgets: await WidgetFamilyWatch.kindsOnScreen(),
            news: PartnerNewsOnPhone.latest(notes: notes, viewer: viewer)?.news,
            asked: OnboardingFlow.goals(in: .standard).contains(Self.widgetsGoal),
            accountStart: OnboardingFlow.startedAt(in: .standard),
            otherOffer: slot.isHeld(byOtherThan: .widget) || otherCard, now: .now)
        guard !Task.isCancelled else { return }
        withAnimation(Motion.spring(0.3)) { store.send(.homeSettled(Self.demo(moment))) }
        if store.state.card != nil { _ = slot.claim(.widget) }
    }

    /// The onboarding goal "Use widgets".
    static let widgetsGoal: OnboardingOptionId = "widgets"

    /// A Debug launch with `-widgetOfferDemo` offers on Home without a server, as if paired.
    static var isDemo: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "widgetOfferDemo") != nil
        #else
        false
        #endif
    }

    /// `-widgetOfferDemo partner` or `goal` makes this open's moment one where that offer is due, for screenshots.
    private static func demo(_ moment: WidgetOfferMoment) -> WidgetOfferMoment {
        #if DEBUG
        var moment = moment
        switch UserDefaults.standard.string(forKey: "widgetOfferDemo") {
        case "partner":
            moment.widgets = []
            moment.news = PartnerArrival(.drawing, at: .now)
        case "goal":
            moment.widgets = []
            moment.news = nil
            moment.asked = true
            moment.accountStart = Calendar.current.date(byAdding: .day, value: -1, to: .now)
        default:
            break
        }
        return moment
        #else
        return moment
        #endif
    }

    private struct Watch: Equatable {
        let watching: Bool
        let homeShown: Bool
        let paired: Bool
        let active: Bool
    }
}

/// The partner's newest drawing or note on this phone: the drawing the widgets show, or a note with words.
enum PartnerNewsOnPhone {
    static func latest(notes: NoteStore, viewer: String) -> (news: PartnerArrival, content: PartnerNewsContent)? {
        let drawing = demoDrawing() ?? LatestDrawing.load()
        let note = notes.latest(notBy: viewer).flatMap { $0.text.isEmpty ? nil : $0 }
        switch (drawing, note) {
        case (let drawing?, let note?) where note.date > drawing.sentAt:
            return (PartnerArrival(.note, at: note.date), .note(text: note.text))
        case (let drawing?, _):
            return (PartnerArrival(.drawing, at: drawing.sentAt), .drawing(drawing))
        case (nil, let note?):
            return (PartnerArrival(.note, at: note.date), .note(text: note.text))
        case (nil, nil):
            return nil
        }
    }

    static func content(notes: NoteStore, viewer: String) -> PartnerNewsContent? {
        latest(notes: notes, viewer: viewer)?.content
    }

    /// With `-widgetOfferDemo partner`, the widgets' sample drawing stands in for the partner's.
    private static func demoDrawing() -> LatestDrawing? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "widgetOfferDemo") == "partner" ? .sample() : nil
        #else
        nil
        #endif
    }
}

/// The widget an offer is about, live: the partner's own drawing or note on a Lock Screen, or the cat's widget on a
/// Home Screen as the gallery draws it.
struct WidgetOfferPreview: View {
    let shown: WidgetOfferShown
    let content: PartnerNewsContent?

    var body: some View {
        switch shown {
        case .partnerNews:
            if let content { PartnerNewsLockPreview(content: content) }
        case .goal:
            WidgetPreview(preview: .cat(.small))
        }
    }
}

extension WidgetOfferMemory {
    nonisolated static let shownKey = "widgetOffersShown"

    /// The app's own preferences. Read where it is used: `UserDefaults` is not `Sendable`, so a closure may not hold
    /// one. A Debug launch with `-widgetOfferDemo` starts as if none had been shown.
    static let preferences = WidgetOfferMemory(
        load: {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "widgetOfferDemo") != nil { return [] }
            #endif
            let saved = UserDefaults.standard.stringArray(forKey: shownKey) ?? []
            return Set(saved.compactMap(WidgetOffer.init(rawValue:)))
        },
        save: { UserDefaults.standard.set($0.map(\.rawValue).sorted(), forKey: shownKey) })
}

/// The card's picture: the partner's drawing or note, or the cat.
struct WidgetOfferArt: View {
    let shown: WidgetOfferShown
    let content: PartnerNewsContent?
    let avatar: String

    var body: some View {
        switch shown {
        case .partnerNews:
            if let content { PartnerNewsThumbnail(content: content) }
        case .goal:
            if let image = UIImage(named: avatar) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                RowIcon(symbol: "cat.fill", size: Size.cardMark, style: .clay)
            }
        }
    }
}
