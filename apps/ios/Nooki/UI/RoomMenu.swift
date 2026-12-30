import FeatureGames
import SwiftUI
import Design
import TipKit
import Transport
import WidgetBridge
import Wire

/// The World's room, named in the header: a tap opens the system menu of the home's rooms, and the kitchen under
/// them while it is on. Swiping the scene never switches rooms; only this does.
struct RoomMenu: View {
    let state: HomeState
    var select: (RoomKind) -> Void

    var body: some View {
        // One room and no kitchen has no menu: its name would be the only choice.
        if state.rooms.variant.hasRoomChoice || state.kitchenOn {
            HStack {
                GlassMenuButton(state.room.title, badge: dishWaiting) {
                    if state.rooms.variant.hasRoomChoice { rooms }
                    if state.kitchenOn { kitchen }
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

    private var rooms: some View {
        Picker("Room", selection: Binding(get: { state.room }, set: select)) {
            ForEach(state.rooms.variant.kinds, id: \.self) { kind in
                Label(kind.title, systemImage: kind.symbol)
                    .tag(kind)
                    .accessibilityIdentifier("roomMenu.\(kind.identifier)")
            }
        }
        .pickerStyle(.inline)
    }

    /// Its own room, entered from here: the recipe book opens, and a visit is cooked in the kitchen's corner, whose
    /// close comes back to the room the menu was opened in.
    private var kitchen: some View {
        Section {
            Button { state.kitchenOpen = true } label: {
                Label {
                    // A menu item draws its title and second line in the system's own styles.
                    Group {
                        Text("Kitchen")
                        if let waiting = waitingLine { Text(waiting) }
                    }
                    .font(.ourioBody)
                } icon: {
                    Image(systemName: "frying.pan.fill")
                }
            }
            .accessibilityIdentifier("roomMenu.Kitchen")
        }
    }

    private var dishWaiting: Bool { state.kitchenOn && !state.kitchen.waiting.isEmpty }

    /// What waits under the cloche, as the item's second line.
    private var waitingLine: String? {
        let waiting = state.kitchen.waiting.count
        guard waiting > 0 else { return nil }
        let who = state.partnerWords.sentenceStart
        return waiting == 1 ? "\(who) cooked you something" : "\(who) cooked you \(waiting) dishes"
    }
}
