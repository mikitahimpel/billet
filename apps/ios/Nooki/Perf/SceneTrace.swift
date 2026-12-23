import Foundation
import os
import QuartzCore

/// When the room stops drawing, is rebuilt, and draws again, for docs/scene-loading.md. Debug builds only: read with
/// `log stream --predicate 'subsystem == "com.ourio.app" && category == "scene"'`. Each line carries the media time in
/// milliseconds, so two lines give the gap between them.
enum SceneTrace {
    #if DEBUG
    private static let signposter = OSSignposter(subsystem: "com.ourio.app", category: "scene")
    private static let logger = Logger(subsystem: "com.ourio.app", category: "scene")
    #endif

    static func event(_ name: StaticString, _ detail: @autoclosure () -> String = "") {
        #if DEBUG
        let now = Int(CACurrentMediaTime() * 1000)
        let text = detail()
        signposter.emitEvent(name, "\(text, privacy: .public)")
        logger.info("scene \(name, privacy: .public) \(text, privacy: .public) t=\(now, privacy: .public)")
        #endif
    }
}
