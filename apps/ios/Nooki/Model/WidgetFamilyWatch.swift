import DrawInterface
import Foundation
import Transport
import WidgetKit
import Wire

/// Counts widget families and kinds as they appear on and leave the Home and Lock Screen (docs/analytics.md).
@MainActor
enum WidgetFamilyWatch {
    private static let seenKey = "widgetFamiliesSeen"
    private static let kindsSeenKey = "widgetKindsSeen"

    static func check(report: EventReporter, defaults: UserDefaults = .standard) async {
        guard let configurations = try? await WidgetCenter.shared.currentConfigurations() else { return }
        let families = Set(configurations.map { name(of: $0.family) })
        let seen = defaults.stringArray(forKey: seenKey).map(Set.init)
        for event in WidgetPresence.events(seen: seen, now: families) { report(event) }
        defaults.set(families.sorted(), forKey: seenKey)

        let kinds = Set(configurations.map { WidgetKindDetail(kind: $0.kind) })
        let kindsSeen = defaults.stringArray(forKey: kindsSeenKey)
            .map { Set($0.compactMap(WidgetKindDetail.init(rawValue:))) }
        for event in WidgetPresence.kindEvents(seen: kindsSeen, now: kinds) { report(event) }
        defaults.set(kinds.map(\.rawValue).sorted(), forKey: kindsSeenKey)
    }

    /// The kinds on the Home and Lock Screen now; nil when WidgetKit could not say.
    static func kindsOnScreen() async -> Set<WidgetKindDetail>? {
        guard let configurations = try? await WidgetCenter.shared.currentConfigurations() else { return nil }
        return Set(configurations.map { WidgetKindDetail(kind: $0.kind) })
    }

    private static func name(of family: WidgetFamily) -> String {
        switch family {
        case .systemSmall: "system-small"
        case .systemMedium: "system-medium"
        case .systemLarge: "system-large"
        case .systemExtraLarge: "system-extra-large"
        case .accessoryCircular: "accessory-circular"
        case .accessoryRectangular: "accessory-rectangular"
        case .accessoryInline: "accessory-inline"
        @unknown default: "other"
        }
    }
}

/// Counts the notifications the extension saw arrive and the ones opened since the app was last in front.
@MainActor
enum PushReceipts {
    static func drain(report: EventReporter) async {
        let kinds = PushKinds.take()
        for kind in kinds.received { report(.pushReceived, detail: kind) }
        for kind in kinds.opened { report(.pushOpened, detail: kind) }
    }
}
