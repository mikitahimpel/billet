import Design
import Foundation
import ServerSync
import Transport

extension AppSettings {
    /// Settings: the cat's nudges, which the server sends. In the app group, beside the streak nudge.
    nonisolated static let catNudgesKey = "cat.nudges"
    /// A change of the switch the server hasn't taken yet.
    nonisolated static let catNudgesPendingKey = "cat.nudges.pending"
}

extension CatNudgeSync {
    static func app(api: APIClient, defaults: UserDefaults = StreakNudge.settings) -> CatNudgeSync {
        nonisolated(unsafe) let defaults = defaults
        return CatNudgeSync(
            send: api.setCatNudges,
            isOn: { defaults.object(forKey: AppSettings.catNudgesKey) as? Bool ?? true },
            isPending: { defaults.bool(forKey: AppSettings.catNudgesPendingKey) },
            setPending: { defaults.set($0, forKey: AppSettings.catNudgesPendingKey) })
    }
}
