import FeatureGames
import SwiftUI
import Design
import TipKit
import Transport
import WidgetBridge
import Wire

/// The World's room, named in the header: a tap opens the system menu of the home's rooms. Swiping the scene never
/// switches rooms; only this does.
struct RoomMenu: View {
    let state: HomeState
    var select: (RoomKind) -> Void

    var body: some View {
        // One room has no menu: its name would be the only choice.
        if state.rooms.variant.hasRoomChoice {
            HStack {
                GlassMenuButton(state.room.title) {
                    Picker("Room", selection: Binding(get: { state.room }, set: select)) {
                        ForEach(state.rooms.variant.kinds, id: \.self) { kind in
                            Label(kind.title, systemImage: kind.symbol)
                                .tag(kind)
                                .accessibilityIdentifier("roomMenu.\(kind.identifier)")
                        }
                    }
                    .pickerStyle(.inline)
                }
                .haptic(.selection, trigger: state.room)
                .accessibilityLabel("Room")
                .accessibilityHint("Opens the list of rooms")
                .accessibilityIdentifier("roomMenu")
                .hint(RoomsHint(), arrowEdge: .top, target: Capsule())
                Spacer(minLength: 0)
            }
        }
    }
}
