import SwiftUI

/// A header control that names where you are and opens the system menu of the other places: the
/// World's room. A glass capsule as tall as the header's buttons, the place's name and a chevron;
/// the menu is the system's, so it grows out of the capsule and closes on a tap outside.
public struct GlassMenuButton<Items: View>: View {
  let title: String
  let symbol: String?
  let badge: Bool
  let items: Items

  /// - Parameter symbol: An SF Symbol before the title.
  /// - Parameter badge: A dot on the capsule while something in the menu wants a look.
  public init(
    _ title: String, symbol: String? = nil, badge: Bool = false,
    @ViewBuilder items: () -> Items
  ) {
    self.title = title
    self.symbol = symbol
    self.badge = badge
    self.items = items()
  }

  public var body: some View {
    Menu {
      items
    } label: {
      HStack(spacing: Space.s) {
        if let symbol {
          Image(systemName: symbol)
            .font(.ourioCallout)
            .accessibilityHidden(true)
        }
        Text(title)
          .font(.ourioHeadline)
          .lineLimit(1)
          .contentTransition(.opacity)
        Image(systemName: "chevron.down")
          .font(.ourioCaption.weight(.bold))
          .foregroundStyle(Ink.glassGlyphSecondary)
          .accessibilityHidden(true)
      }
      .foregroundStyle(Ink.glassGlyph)
      .padding(.horizontal, Space.l)
      .frame(height: Size.control)
      // The glass sits behind the label and takes no touch itself: over the RealityKit room a
      // glass view on the control swallows the tap.
      .background { Color.clear.glass(.capsule, role: .control).allowsHitTesting(false) }
      .contentShape(.capsule)
      .glassControlBadge(shown: badge) {
        Color.clear
          .frame(width: Self.dot, height: Self.dot)
          .glassBadge(.blushPink)
          .offset(x: -Space.xs, y: Space.xs)
      }
    }
    .menuIndicator(.hidden)
    .menuStyle(.button)
    .buttonStyle(.plain)
    .accessibilityValue(title)
  }

  // The same dot as `GlassIconButton`'s, so every header control says it alike.
  private static var dot: CGFloat { 10 }
}

#Preview("Glass menu button") {
  @Previewable @State var room = "Living room"
  BothSchemes {
    HStack {
      GlassMenuButton(room, badge: room == "Bedroom") {
        Picker("Room", selection: $room) {
          Label("Living room", systemImage: "sofa.fill").tag("Living room")
          Label("Bedroom", systemImage: "bed.double.fill").tag("Bedroom")
        }
        .pickerStyle(.inline)
        Divider()
        Button("Kitchen", systemImage: "frying.pan.fill") {}
      }
      Spacer(minLength: 0)
    }
    .padding(Space.gutter)
    .background(RoomBackdrop())
  }
}
