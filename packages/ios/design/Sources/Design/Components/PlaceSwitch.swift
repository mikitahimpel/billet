import SwiftUI

/// Where you are among a few places, in a header: the World's rooms, Moments' Photos | Board. One
/// `GlassMenuButton` naming the place, with the system menu of all of them; never a segmented
/// control, so the header holds the same capsule in every mode and on every phone.
public struct PlaceSwitch<Value: Hashable>: View {
  let label: String
  let places: [(value: Value, title: String)]
  @Binding var selection: Value
  let identifier: String
  let badge: Bool

  /// - Parameter label: What the switch chooses, for VoiceOver ("Room").
  /// - Parameter identifier: The control's accessibility identifier; each place is found by its title.
  /// - Parameter badge: A dot on the capsule while one of the places wants a look.
  public init(
    _ label: String, places: [(value: Value, title: String)], selection: Binding<Value>,
    identifier: String, badge: Bool = false
  ) {
    self.label = label
    self.places = places
    _selection = selection
    self.identifier = identifier
    self.badge = badge
  }

  public var body: some View {
    GlassMenuButton(places.first { $0.value == selection }?.title ?? label, badge: badge) {
      Picker(label, selection: $selection) { options }
        .pickerStyle(.inline)
    }
    .accessibilityLabel(label)
    .accessibilityValue(places.first { $0.value == selection }?.title ?? "")
    .accessibilityIdentifier(identifier)
    .haptic(.selection, trigger: selection)
  }

  private var options: some View {
    ForEach(places, id: \.value) { place in
      Text(place.title).font(.ourioCallout).tag(place.value)
    }
  }
}

#Preview("Place switch") {
  @Previewable @State var room = "Living room"
  @Previewable @State var mode = "Photos"
  BothSchemes {
    VStack(alignment: .leading, spacing: Space.l) {
      PlaceSwitch(
        "Room", places: ["Living room", "Bedroom", "Kitchen"].map { ($0, $0) },
        selection: $room, identifier: "roomSwitch", badge: true)
      PlaceSwitch(
        "Moments", places: [("Photos", "Photos"), ("Board", "Board")], selection: $mode,
        identifier: "momentsMode")
    }
    .padding(Space.gutter)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoomBackdrop())
  }
}
