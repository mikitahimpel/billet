import Foundation

/// The moment the mysteries read their pace at. A beat opens the day after the last one was compared; Labs can run
/// the case a day ahead so the next beat opens at once and a whole episode can be played in one sitting.
nonisolated enum StoryClock {
    static let labsAheadKey = "labs.storyAhead"
    private static let aDay: TimeInterval = 24 * 60 * 60

    @Sendable static func now() -> Date {
        #if DEBUG || LABS_YES
        if UserDefaults.standard.bool(forKey: labsAheadKey) { return Date().addingTimeInterval(aDay) }
        #endif
        return Date()
    }
}
