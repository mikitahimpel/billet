import Design
import RoomInterface
import SwiftUI

/// What stands in for the room while it is not drawn: a picture of the room as it was. It fades out over the room
/// once the room has drawn whole, so the room is never seen empty or filling in (docs/scene-loading.md).
enum RoomPicture {
    /// The screen as it last showed the room, kept by the system's renderer.
    case screen(UIView)
    /// The room as an earlier launch kept it.
    case kept(UIImage)
}

/// How long the cover takes to fade out over the room: the scale's standard move, as the room comes in whole.
enum RoomCoverTiming {
    static let fade = Motion.standard
}

/// The picture over the room while the cover stands. Never takes a touch: the live room under it takes them, so a tap
/// on her while the cover fades reaches her.
struct RoomCover: View {
    let controller: RoomController

    var body: some View {
        let state = controller.cover.state
        ZStack {
            if state.stand == .picture, let picture = controller.picture {
                Group {
                    switch picture {
                    case .screen(let view):
                        SnapshotView(view: view)
                            .id(ObjectIdentifier(view))
                    case .kept(let image):
                        Image(uiImage: image)
                            .resizable()
                    }
                }
                .opacity(state.isLifting ? 0 : 1)
                .animation(Motion.fade(RoomCoverTiming.fade), value: state.isLifting)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: state.stand == nil) { _, gone in
            if gone { controller.coverFaded() }
        }
    }
}
