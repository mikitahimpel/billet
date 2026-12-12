import SwiftUI

/// One of a few looks of the same thing (a colour of a piece, a coat), as a small round picture in
/// a well; the chosen one is ringed in honey. The hit area is `Size.control` whatever the picture's
/// side. Several sit in a `FlowRow`, so they wrap instead of widening a card.
public struct SwatchButton<Picture: View>: View {
  let label: String
  let isOn: Bool
  let action: () -> Void
  let picture: Picture
  @ScaledMetric(relativeTo: .body) private var side = Size.tileMark

  public init(
    _ label: String, isOn: Bool, action: @escaping () -> Void,
    @ViewBuilder picture: () -> Picture
  ) {
    self.label = label
    self.isOn = isOn
    self.action = action
    self.picture = picture()
  }

  public var body: some View {
    Button(action: action) {
      picture
        .frame(width: side, height: side)
        .background(Ink.well, in: .circle)
        .overlay {
          Circle().strokeBorder(isOn ? Color.honey : Ink.separator, lineWidth: isOn ? 2 : 1)
        }
        .frame(minWidth: Size.control, minHeight: Size.control)
        .contentShape(.circle)
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityLabel(label)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}

#Preview("Swatches") {
  BothSchemes {
    FlowRow(spacing: Space.xs) {
      ForEach(["Honey", "Sage", "Terracotta"], id: \.self) { name in
        SwatchButton(name, isOn: name == "Sage", action: {}) {
          Circle().fill(Ink.surfaceRaised).padding(Space.xs)
        }
      }
    }
    .padding(Space.gutter)
  }
}
