import Design
import RoomInterface
import SwiftUI

/// What stands in for the room while it is not drawn: a picture of the screen as it last showed the room. It fades
/// out over the room once the room has drawn whole, so the room is never seen empty or filling in
/// (docs/scene-loading.md).
enum RoomPicture {
    /// The screen as it last showed the room, kept by the system's renderer, and the room it showed.
    case screen(UIView, of: RoomScene)
}

/// How long the cover takes to fade out over the room: the scale's standard move, as the room comes in whole.
enum RoomCoverTiming {
    static let fade = Motion.standard
}

/// The picture over the room while the cover stands. It takes every touch until it has faded: a drag let through
/// would turn the live room under a picture that stays put, and two rooms would show at once.
struct RoomCover: View {
    let controller: RoomController

    var body: some View {
        let state = controller.cover.state
        let stands = state.stand != nil
        ZStack {
            if state.stand == .picture, case .screen(let view, _) = controller.picture {
                SnapshotView(view: view)
                    .id(ObjectIdentifier(view))
                    .opacity(state.isLifting ? 0 : 1)
                    .animation(Motion.fade(RoomCoverTiming.fade), value: state.isLifting)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        // A gesture of its own, so the touch ends here and the room's gestures underneath never begin.
        .onTapGesture {}
        .ignoresSafeArea()
        .allowsHitTesting(stands)
        .accessibilityElement()
        .accessibilityLabel("The room is loading")
        .accessibilityHidden(!stands)
        .accessibilityIdentifier("room-cover")
        .onChange(of: state.stand == nil) { _, gone in
            if gone { controller.coverFaded() }
        }
    }
}
