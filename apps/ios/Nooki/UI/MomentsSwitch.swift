import Design
import SwiftUI

/// Photos | Board, the Moments tab's place in the header: the same `PlaceSwitch` as the World's rooms, in the same
/// spot.
struct MomentsSwitch: View {
    @Bindable var state: HomeState

    var body: some View {
        PlaceSwitch(
            "Moments", places: [(MomentsMode.photos, "Photos"), (MomentsMode.board, "Board")],
            selection: $state.momentsMode, identifier: "momentsMode"
        )
        .accessibilityHint("Switches between Photos and Board")
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
