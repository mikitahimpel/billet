import Foundation
import Wire

/// The app's registration point for feature modules: one line per module (docs/modules.md). Its two targets go in
/// `project.yml`; nothing else in the app names a module's types.
enum AppModules {
    static let all: [AppModuleEntry] = [
        TiersModule.entry,
    ]

    /// Every module's events, which the saved event queue must decode.
    static var events: [EventName] { all.flatMap(\.events) }

    /// A decoder that accepts the modules' events besides the core's.
    static func eventDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.userInfo[EventName.moduleEventsKey] = events
        return decoder
    }
}
