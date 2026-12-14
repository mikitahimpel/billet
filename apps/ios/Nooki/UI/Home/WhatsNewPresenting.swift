import Design
import FeatureWhatsNew
import SwiftUI
import WhatsNewInterface

/// Puts up the What's new sheet the launch owes, once Home is on screen, in front, with no onboarding, splash or
/// other sheet over it. While another sheet is up, it keeps waiting.
struct WhatsNewPresenting: ViewModifier {
    /// The splash has lifted and onboarding is done.
    let homeShown: Bool
    /// Read only while the sheet is up.
    let portrait: () -> UIImage?

    @Environment(WhatsNewStore.self) private var store: WhatsNewStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.haptics) private var haptics

    /// How long Home stays clear before the sheet comes up: the splash finishes fading, and a sheet the same launch
    /// opens by itself (a deep link, an invite) gets there first.
    private static let settle = Duration.seconds(1)

    func body(content: Content) -> some View {
        content
            .task(id: Watch(waiting: store?.state.isWaiting == true, homeShown: homeShown,
                            active: scenePhase == .active)) {
                await waitForClearHome()
            }
            .sheet(isPresented: presented) {
                if let release = store?.state.shown {
                    WhatsNewSheet(release: release, close: { store?.send(.closed) }) { art }
                }
            }
    }

    @ViewBuilder private var art: some View {
        if let portrait = portrait() {
            Image(uiImage: portrait).resizable()
        }
    }

    /// Continue closes it through the store, after `PrimaryButton` has played its confirm; the bar's close and a
    /// swipe down come through here.
    private var presented: Binding<Bool> {
        Binding(
            get: { store?.state.shown != nil },
            set: { shown in
                guard !shown, store?.state.shown != nil else { return }
                haptics.play(.selection)
                store?.send(.closed)
            })
    }

    private func waitForClearHome() async {
        guard let store, store.state.isWaiting, homeShown, scenePhase == .active else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.settle)
            guard !Task.isCancelled else { return }
            if !Hints.keyWindowIsPresenting() {
                store.send(.homeClear)
                return
            }
        }
    }

    private struct Watch: Equatable {
        let waiting: Bool
        let homeShown: Bool
        let active: Bool
    }
}

extension WhatsNewMemory {
    nonisolated static let seenKey = "whatsNewSeenVersion"

    /// The app's own preferences, which 1.0 never wrote this key to. Read where it is used: `UserDefaults` is not
    /// `Sendable`, so a closure may not hold one.
    static let preferences = WhatsNewMemory(
        load: { UserDefaults.standard.string(forKey: seenKey).flatMap(AppVersion.init) },
        save: { UserDefaults.standard.set($0.description, forKey: seenKey) })
}

extension AppVersion {
    /// This build's marketing version; nil only in a bundle without one.
    static var bundle: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }
}
