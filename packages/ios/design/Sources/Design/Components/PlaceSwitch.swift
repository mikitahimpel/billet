import SwiftUI

/// Where you are among a few places, in a header: the World's rooms, Moments' Photos | Board. Up to
/// `PlaceSwitch.mostShown` places are all in view as the system's segmented control, on its own
/// glass track: one tap, the system's thumb and its animation. More than that, or a row too narrow
/// for them, and the same control is a `GlassMenuButton` naming the place, with the system menu of
/// all of them.
public struct PlaceSwitch<Value: Hashable>: View {
  /// Past this many, segments would crowd an SE's header.
  public static var mostShown: Int { 3 }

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
    Group {
      if places.count <= Self.mostShown {
        // A row too narrow for every segment (an SE's header beside its buttons) takes the menu.
        ViewThatFits(in: .horizontal) {
          segmented
          menu
        }
      } else {
        menu
      }
    }
    .haptic(.selection, trigger: selection)
  }

  private var segmented: some View {
    Picker(label, selection: $selection) { options }
      .pickerStyle(.segmented)
      .controlSize(.large)
      .fixedSize()
      .frame(height: Size.control)
      .glassControlBadge(shown: badge) { dot }
      .accessibilityIdentifier(identifier)
  }

  private var menu: some View {
    GlassMenuButton(places.first { $0.value == selection }?.title ?? label, badge: badge) {
      Picker(label, selection: $selection) { options }
        .pickerStyle(.inline)
    }
    .accessibilityLabel(label)
    .accessibilityIdentifier(identifier)
  }

  private var options: some View {
    ForEach(places, id: \.value) { place in
      Text(place.title).font(.ourioCallout).tag(place.value)
    }
  }

  private var dot: some View {
    Color.clear
      .frame(width: Self.dotSize, height: Self.dotSize)
      .glassBadge(.blushPink)
      .offset(x: -Space.xs, y: Space.xs)
  }

  // The same dot as `GlassIconButton`'s, so every header control says it alike.
  private static var dotSize: CGFloat { 10 }
}

#Preview("Place switch") {
  @Previewable @State var room = "Living room"
  @Previewable @State var mode = "Photos"
  @Previewable @State var many = "Living room"
  BothSchemes {
    VStack(alignment: .leading, spacing: Space.l) {
      PlaceSwitch(
        "Room", places: ["Living room", "Bedroom", "Kitchen"].map { ($0, $0) },
        selection: $room, identifier: "roomSwitch", badge: true)
      PlaceSwitch(
        "Moments", places: [("Photos", "Photos"), ("Board", "Board")], selection: $mode,
        identifier: "momentsMode")
      PlaceSwitch(
        "Room",
        places: ["Living room", "Bedroom", "Kitchen", "Garden"].map { ($0, $0) },
        selection: $many, identifier: "manyRooms")
    }
    .padding(Space.gutter)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoomBackdrop())
  }
}
