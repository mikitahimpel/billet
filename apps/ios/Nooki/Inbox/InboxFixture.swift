#if DEBUG
import FeatureInbox
import Foundation
import Transport
import Wire

/// A day and a half of a pair's activity, for previews, tests and screenshots: `-inboxFixture YES` lists it,
/// `-inboxFixture quiet` moves all but the newest item to yesterday, and `-inboxFixtureDelay 2` answers after
/// two seconds.
enum InboxFixture {
    /// The model the launch arguments ask for, nil for the server's.
    static func fromLaunch(_ defaults: UserDefaults = .standard) -> InboxModel? {
        let delay = Duration.seconds(defaults.double(forKey: "inboxFixtureDelay"))
        switch defaults.string(forKey: "inboxFixture") {
        case "quiet": return model(.quiet, delay: delay)
        case "YES", "1", "true": return model(.items, delay: delay)
        default: return nil
        }
    }

    static func items(now: Date = .now) -> [ActivityItem] {
        func at(_ minutesAgo: Double) -> Int { Int((now.timeIntervalSince1970 - minutesAgo * 60) * 1000) }
        return [
            ActivityItem(id: "cat:fed-1", at: at(4), actor: .partner, event: .catFed(grams: 40), target: .cat),
            ActivityItem(
                id: "note:d-1", at: at(25), actor: .partner, event: .noteSent(note: NoteId("d-1"), kind: "Drawing"),
                target: .moments(NoteId("d-1"))),
            ActivityItem(id: "cat:nap-1", at: at(70), actor: .cat, event: .catSlept, target: .cat),
            ActivityItem(
                id: "cat:water-1", at: at(150), actor: .partner, event: .plantWatered(plant: "monstera"),
                target: .plant("monstera")),
            ActivityItem(
                id: "coin:buy-1", at: at(190), actor: .me, event: .purchased(offer: nil, items: ["lamp"], coins: 140),
                target: .shopItem("lamp")),
            ActivityItem(id: "streak:12", at: at(60 * 20), actor: .partner, event: .streakReached(days: 12)),
            ActivityItem(
                id: "cat:game-1", at: at(60 * 26), actor: .partner,
                event: .catGamePlayed(game: "feeding-scale", score: 92, won: true), target: .cat),
            ActivityItem(
                id: "note:t-1", at: at(60 * 30), actor: .me, event: .noteSent(note: NoteId("t-1"), kind: "Text"),
                target: .note(NoteId("t-1"))),
        ]
    }

    /// The items with only the newest left today, the way a quiet day starts.
    static func quietItems(now: Date = .now) -> [ActivityItem] {
        let day = 24 * 60 * 60 * 1000
        let all = items(now: now)
        return Array(all.prefix(1)) + all.dropFirst().map {
            ActivityItem(id: $0.id, at: $0.at - day, actor: $0.actor, event: $0.event, target: $0.target)
        }
    }

    enum Scenario {
        case items, quiet, empty, failed, loading
        /// Signed in with no partner: the server has no pair to list.
        case unpaired
    }

    /// A model that answers from the fixture: the newest three are unread until marked.
    static func model(_ scenario: Scenario = .items, now: Date = .now, delay: Duration = .zero) -> InboxModel {
        let items: [ActivityItem] =
            switch scenario {
            case .items: items(now: now)
            case .quiet: quietItems(now: now)
            case .empty, .failed, .loading, .unpaired: []
            }
        return InboxModel(
            list: { (before) async throws(TransportError) in
                try? await Task.sleep(for: delay)
                switch scenario {
                case .failed: throw TransportError.network("offline")
                case .unpaired: throw TransportError.api(.notFound)
                case .loading:
                    try? await Task.sleep(for: .seconds(3600))
                    throw TransportError.network("cancelled")
                case .items, .quiet, .empty: return ActivityResponse(items: before == nil ? items : [], unread: items.isEmpty ? 0 : 3)
                }
            },
            markRead: { (_) async throws(TransportError) in ActivityUnreadResponse(unread: 0) },
            timeout: scenario == .loading ? .seconds(3600) : .seconds(15))
    }
}

extension ActivityItem {
    /// A fixture item with the cursor the server would give it: `at` padded to 16 digits, `~`, the id.
    nonisolated init(
        id: String, at: Int, actor: ActivityActor, event: ActivityEvent, target: ActivityTarget? = nil
    ) {
        let digits = String(at)
        let cursor = String(repeating: "0", count: max(0, 16 - digits.count)) + digits + "~" + id
        self.init(id: id, at: at, actor: actor, event: event, target: target, cursor: cursor)
    }
}
#endif
