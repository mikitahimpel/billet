import FeatureGames
import SwiftUI
import Design
import TipKit
import Transport
import WidgetBridge
import Wire

/// The World's place in the header: the home's rooms, and the kitchen beside them while it is on, as one
/// `PlaceSwitch`. Swiping the scene never switches rooms; only this does.
struct RoomSwitch: View {
    let state: HomeState
    var select: (RoomKind) -> Void

    var body: some View {
        // One room and no kitchen has no switch: its name would be the only choice.
        if places.count > 1 {
            PlaceSwitch("Room", places: places, selection: selection, identifier: "roomSwitch", badge: dishWaiting)
                .accessibilityHint("Switches the room")
                .hint(RoomsHint(), arrowEdge: .top, target: Capsule())
        }
    }

    private var places: [(value: RoomPlace, title: String)] {
        var places = state.rooms.variant.kinds.map { (value: RoomPlace.room($0), title: $0.title) }
        if state.kitchenOn { places.append((value: .kitchen, title: "Kitchen")) }
        return places
    }

    /// The room shown stays chosen while the kitchen is open: it is a place entered from here, whose recipe book
    /// opens over the room and whose close comes back to it.
    private var selection: Binding<RoomPlace> {
        Binding(get: { .room(state.room) }, set: { place in
            switch place {
            case .room(let kind): select(kind)
            case .kitchen: state.kitchenOpen = true
            }
        })
    }

    private var dishWaiting: Bool { state.kitchenOn && !state.kitchen.waiting.isEmpty }
}

/// A place the World's switch offers.
enum RoomPlace: Hashable {
    case room(RoomKind)
    case kitchen
}
