import Design
import Foundation

extension Haptics {
    /// The Settings switch, read at every play so turning it off applies at once. The app's root puts it in the
    /// environment and hands it to the stores; nothing else reads the switch.
    static let setting = Haptics {
        UserDefaults.standard.object(forKey: AppSettings.hapticsKey) as? Bool ?? true
    }
}
