import SwiftUI
import Transport

extension EnvironmentValues {
    /// The launch's event queue, for a view that counts what it alone sees (where an invite link was shared).
    /// Records nothing in a build without a server.
    @Entry var eventReporter: EventReporter = .none
}
