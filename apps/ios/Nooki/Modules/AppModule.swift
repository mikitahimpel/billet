import BilletKit
import Design
import RoomInterface
import SwiftUI
import Transport
import Wire

/// What a feature module may read of Home: facts, never `HomeState`, so a module never reaches into the app.
struct ModuleContext {
    /// The partner's name when this phone has it; copy says "your partner" otherwise.
    let partner: String?
    let paired: Bool
    let events: EventReporter
    /// Opens the way to invite a partner, for a module that needs one.
    let invite: () -> Void
    /// The app's Ourio Plus sheet, for a module's "See Ourio Plus"; empty where Plus can't be offered.
    let plusSheet: () -> AnyView
}

/// A module's line on the play place's sheet. `news` is a move by the partner the place glows for until it is seen.
struct ModulePlayLine {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    /// What is going on now, nil when nothing is.
    let going: String?
    let news: PlayPlaceMachine.News?
}

/// The signed-in HTTP calls a module's client is made from.
struct ModuleHTTP: Sendable {
    let http: HTTPService
    let token: @Sendable () async -> String?
}

/// A feature module as the app sees it (docs/modules.md): its model, made once per server session, and what it
/// draws in the Us tab and the play place. A module that is closed to this phone draws nothing.
@MainActor
protocol AppModule: AnyObject {
    /// The same as its contracts' key (`tier-lists`).
    var key: String { get }
    /// Its card in the Us tab, above the games' posters; nil draws none. `open` shows its sheet.
    func usCard(_ context: ModuleContext, open: @escaping () -> Void) -> AnyView?
    /// Its line on the play place's sheet, or none.
    func playLine(_ context: ModuleContext) -> ModulePlayLine?
    /// The full sheet its card and its line open.
    func sheet(_ context: ModuleContext) -> AnyView
    /// The Us tab came on screen, or the pair changed: read again.
    func appeared()
    /// Its sheet is about to open, from its card or its play line.
    func opened()
    /// Its sheet went down.
    func closed()
}

/// One module's registration: its key, its events (so the ones waiting on the phone decode after a relaunch) and
/// how its model is made.
struct AppModuleEntry {
    let key: String
    let events: [EventName]
    let make: @MainActor (ModuleHTTP, EventReporter, ModuleMemory) -> any AppModule
}

/// What a module keeps on this phone across launches, each value under a key of the module's own.
struct ModuleMemory {
    /// What its Us card last showed.
    let card: CardMemory
    let defaults: UserDefaults
    let module: String

    func value<Value: Codable & Sendable>(_ name: String) -> LastKnown<Value> {
        .stored(in: defaults, key: "\(module).\(name)")
    }
}
