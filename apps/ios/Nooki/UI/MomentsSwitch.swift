import Design
import SwiftUI

/// Photos | Board, the Moments tab's switch, in the header's slot and glass container under its controls.
struct MomentsSwitch: View {
    @Bindable var state: HomeState

    var body: some View {
        GlassSegmented(
            [(MomentsMode.photos, "Photos"), (MomentsMode.board, "Board")],
            selection: $state.momentsMode,
            identifier: "momentsMode"
        )
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Moments")
        .accessibilityValue(state.momentsMode == .board ? "Board" : "Photos")
        .accessibilityHint("Switches between Photos and Board")
        .frame(height: Size.control)
    }
}
