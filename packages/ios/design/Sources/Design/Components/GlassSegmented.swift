import SwiftUI

/// Floats over a room, inside the bar's `GlassGroup`; on a plain screen use a native picker. Segments
/// that don't fit the width scroll sideways inside the one glass capsule, the chosen one brought into
/// view, so nothing scrolled under the bar shows between them.
public struct GlassSegmented<Value: Hashable>: View {
  static var inset: CGFloat { Space.xs }

  let segments: [(value: Value, title: String)]
  @Binding var selection: Value
  let identifier: String
  let identifiers: [Value: String]
  let symbols: [Value: String]

  @Namespace private var thumb
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// - Parameter identifier: Prefix of each segment's accessibility identifier, `"<identifier>.<title>"`.
  /// - Parameter identifiers: A segment's own identifier suffix where it must not follow a title that is reworded.
  /// - Parameter symbols: An SF Symbol before a segment's title.
  public init(
    _ segments: [(value: Value, title: String)], selection: Binding<Value>, identifier: String,
    identifiers: [Value: String] = [:], symbols: [Value: String] = [:]
  ) {
    self.segments = segments
    _selection = selection
    self.identifier = identifier
    self.identifiers = identifiers
    self.symbols = symbols
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      row
      scrollingRow
    }
    .glass(.capsule, role: .bar)
    .haptic(.selection, trigger: selection)
    .accessibilityElement(children: .contain)
  }

  /// Inside the capsule, segments that run past its ends fade out over a segment's own side
  /// padding, so one scrolled half out reads as more to come rather than a word cut at the rim. A
  /// segment at rest keeps its title clear of the fade.
  private var scrollingRow: some View {
    ScrollViewReader { reader in
      ScrollView(.horizontal) {
        row
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
      .mask { EdgeFade(width: Space.l) }
      .clipShape(.capsule)
      .onChange(of: selection, initial: true) { _, value in
        withAnimation(Motion.spring(0.3)) { reader.scrollTo(value, anchor: .center) }
      }
    }
  }

  private var row: some View {
    HStack(spacing: 0) {
      ForEach(segments, id: \.value) { segment in
        let isSelected = segment.value == selection
        // Set without an animation: what the selection shows swaps at once, and only the thumb glides.
        Button {
          selection = segment.value
        } label: {
          Label {
            Text(segment.title)
          } icon: {
            if let symbol = symbols[segment.value] {
              Image(systemName: symbol).imageScale(.small)
            }
          }
          .labelStyle(SegmentLabelStyle())
          .font(.ourioCallout.weight(isSelected ? .semibold : .medium))
          .foregroundStyle(isSelected ? Ink.glassGlyph : Ink.glassGlyphSecondary)
          .lineLimit(1)
          .padding(.horizontal, Space.l)
          .frame(minWidth: 72, minHeight: Size.control - 2 * Self.inset)
          .background {
            if isSelected {
              Capsule().fill(Ink.glassSelection)
                .overlay { Capsule().strokeBorder(Ink.selectionRim, lineWidth: 1) }
                .matchedGeometryEffect(id: "thumb", in: thumb)
            }
          }
          .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifier).\(identifiers[segment.value] ?? segment.title)")
        .id(segment.value)
      }
    }
    .padding(Self.inset)
    .animation(reduceMotion ? nil : Motion.spring(0.25), value: selection)
  }
}

/// Opaque in the middle, clear at both ends over `width`.
private struct EdgeFade: View {
  let width: CGFloat

  var body: some View {
    HStack(spacing: 0) {
      LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
        .frame(width: width)
      Color.black
      LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
        .frame(width: width)
    }
  }
}

/// The icon only when there is one, so a segment without a symbol keeps its title centred.
private struct SegmentLabelStyle: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Space.xs + 1) {
      configuration.icon
      configuration.title
    }
  }
}

#Preview("Glass segmented") {
  @Previewable @State var room = "Room"
  BothSchemes {
    GlassSegmented(
      [("Room", "Living room"), ("City", "Bedroom")], selection: $room, identifier: "roomSwitch",
      identifiers: ["Room": "Room", "City": "City"]
    )
    .padding(Space.gutter)
    .background(RoomBackdrop())
  }
}

#Preview("Glass segmented, scrolling") {
  @Previewable @State var shelf = "Today"
  let shelves = [
    ("Today", "sparkles"), ("Furniture", "chair.lounge.fill"), ("Decor", "leaf.fill"),
    ("Room", "house.fill"), ("Inks", "paintpalette.fill"), ("Notes", "envelope.fill"),
  ]
  BothSchemes {
    GlassSegmented(
      shelves.map { ($0.0, $0.0) }, selection: $shelf, identifier: "shelves",
      symbols: Dictionary(uniqueKeysWithValues: shelves)
    )
    .padding(Space.gutter)
    .background(RoomBackdrop())
  }
}
