import FeatureShop
import Foundation
import Observation
import Transport
import WidgetBridge
import Wire

/// Which of Mochi's rooms this pair's Home offers: the `rooms` experiment, a Labs choice on this phone, or both.
/// The server's answer replaces the kept copy on every read and is saved for launch and offline. A phone without a
/// partner, or one the server said nothing to, has both rooms.
@MainActor
@Observable
final class RoomsChoice {
    static let remoteKey = "remote-flags"
    static let labsKey = "labs.rooms"
    static let labsModesKey = "labs.modes"
    static let labsCoinPacksKey = "labs.coin-packs"

    private(set) var remote: RemoteFlags
    /// Set from Labs to look at a variant on purpose; nil follows the test.
    var labs: RoomsVariant? {
        didSet { defaults.set(labs?.remoteVariant, forKey: Self.labsKey) }
    }

    /// Game modes switched on or off from Labs on this phone; a mode left out follows `modesStartOn`. A Release
    /// build without Labs ignores them (`flags`).
    var labsModes: [GameMode: Bool] {
        didSet { defaults.set(Dictionary(uniqueKeysWithValues: labsModes.map { ($0.key.rawValue, $0.value) }),
                              forKey: Self.labsModesKey) }
    }

    /// A TestFlight build made with Labs is the owner's test build: every game mode starts on there, so each can be
    /// played without a switch. Debug builds, and with them the tests, follow the server.
    nonisolated static let modesStartOn: Bool = {
        #if LABS_YES
        true
        #else
        false
        #endif
    }()

    /// Switched on from Labs to sell coin packs on this phone before the server's `payments` flag is on for the pair:
    /// a sandbox purchase test on the dev server, whose purchase routes are open to every pair. A Release build
    /// without Labs ignores it (`servedFlags`).
    var labsCoinPacks: Bool {
        didSet { defaults.set(labsCoinPacks, forKey: Self.labsCoinPacksKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        remote = defaults.data(forKey: Self.remoteKey).flatMap { try? JSONDecoder().decode(RemoteFlags.self, from: $0) }
            ?? RemoteFlags()
        labs = defaults.string(forKey: Self.labsKey).flatMap(RoomsVariant.init(remoteVariant:))
        let modes = defaults.dictionary(forKey: Self.labsModesKey) as? [String: Bool] ?? [:]
        labsModes = Dictionary(uniqueKeysWithValues: modes.compactMap { key, on in
            GameMode(rawValue: key).map { ($0, on) }
        })
        labsCoinPacks = defaults.bool(forKey: Self.labsCoinPacksKey)
    }

    /// The pair's flags as this phone plays them: the server's, with the Labs switches on top in a Labs build.
    var flags: RemoteFlags {
        #if DEBUG || LABS_YES
        remote.overriding(Self.startingModes.merging(labsModes) { _, chosen in chosen })
        #else
        remote
        #endif
    }

    /// The server's flags as the Us tab and the Shop read them: `payments` is on in a Labs build whose coin packs
    /// switch is on. Game modes come from `flags` instead.
    var servedFlags: RemoteFlags {
        #if DEBUG || LABS_YES
        labsCoinPacks ? remote.setting(CoinPacksModel.flag, to: "on") : remote
        #else
        remote
        #endif
    }

    func isOn(_ mode: GameMode) -> Bool { mode.isOn(in: flags) }

    private static var startingModes: [GameMode: Bool] {
        guard modesStartOn else { return [:] }
        return Dictionary(uniqueKeysWithValues: GameMode.allCases.map { ($0, true) })
    }

    var variant: RoomsVariant { RoomsVariant.resolved(labs: labs, remote: remote) }

    /// Asks the server for the pair's variants. A failed request changes nothing.
    func refresh(_ api: APIClient) async {
        guard let response = try? await api.flags() else { return }
        let assignments = Dictionary(response.flags.map { ($0.key, $0.variant) }, uniquingKeysWith: { first, _ in first })
        set(RemoteFlags(assignments: assignments))
    }

    /// Forgets the pair's variants, for a phone that has no partner: they belong to the pair.
    func forget() { set(RemoteFlags()) }

    private func set(_ flags: RemoteFlags) {
        guard flags != remote else { return }
        remote = flags
        defaults.set(try? JSONEncoder().encode(flags), forKey: Self.remoteKey)
    }
}

extension RoomKind {
    init(_ room: OurioRoom) {
        switch room {
        case .room: self = .home
        case .city: self = .city
        }
    }

    /// The word `RoomOpened` carries.
    var eventDetail: String {
        switch self {
        case .home: "room"
        case .city: "city"
        }
    }
}

extension RoomsVariant {
    var kinds: [RoomKind] { rooms.map(RoomKind.init) }

    var title: String {
        switch self {
        case .both: "Both rooms"
        case .roomOnly: "Living room only"
        case .cityOnly: "Bedroom only"
        }
    }
}
