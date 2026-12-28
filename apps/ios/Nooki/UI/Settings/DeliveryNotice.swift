import Design
import MomentsInterface
import WidgetInterface
import WidgetUI
import SwiftUI
import UsInterface

/// One calm row while this phone's alerts are off, so a partner's note is never missed without a word; nothing
/// otherwise. Checked again each time the app comes back, which is when someone returns from Settings.
///
/// The first frame draws what the last check found, so the row never fades in over a list and pushes it down
/// (docs/design-system.md, rule 20); only a check that disagrees changes it.
struct DeliveryNotice: View {
    let partner: String
    /// Around the row only while it shows, so a hidden notice takes no room.
    var insets = EdgeInsets()

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DeliveryNotice.alertsOffKey) private var alertsOff = false

    static let alertsOffKey = "deliveryNotice.alertsOff"

    private var line: String? {
        DeliveryHealth.notice(partner: partner, notificationsAllowed: !alertsOff)
    }

    var body: some View {
        // A stack rather than a Group: it stays in the tree with nothing in it, so the check below still runs.
        VStack(spacing: 0) {
            if let line {
                Button {
                    Task {
                        await DeliveryHealth.turnOn()
                        alertsOff = await !DeliveryHealth.check().notificationsAllowed
                    }
                } label: {
                    Row("Turn on notifications", detail: line, symbol: "bell.badge.fill", tint: UsTint.honey.color) {
                        RowChevron()
                    }
                }
                .buttonStyle(PressScaleStyle())
                .cardSurface()
                .transition(.opacity)
                .accessibilityIdentifier("deliveryNotice")
                .padding(insets)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let off = await !DeliveryHealth.check().notificationsAllowed
            guard off != alertsOff else { return }
            withAnimation(Motion.fade()) { alertsOff = off }
        }
    }
}
