import SwiftUI

/// A round control on content: add to a list, the next picture, a small action beside a row. Opaque;
/// over the room or a canvas the control is `GlassIconButton` instead.
public struct RoundButton: View {
  public enum Style: Hashable, Sendable {
    case quiet
    /// The screen's one accented control.
    case honey
  }

  public enum Scale: Hashable, Sendable {
    /// A header control's size, beside a row or in a card.
    case regular
    /// The pair of choices under a deck of cards (pass and love), the screen's main controls.
    case large

    var side: CGFloat {
      switch self {
      case .regular: Size.control
      case .large: Size.roundLarge
      }
    }

    var font: Font {
      switch self {
      case .regular: .ourioHeadline
      case .large: .ourioTitle
      }
    }
  }

  let symbol: String
  let label: String
  let style: Style
  let scale: Scale
  let action: () -> Void
  @Environment(\.isEnabled) private var isEnabled

  public init(
    symbol: String, label: String, style: Style = .quiet, scale: Scale = .regular,
    action: @escaping () -> Void
  ) {
    self.symbol = symbol
    self.label = label
    self.style = style
    self.scale = scale
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(scale.font)
        .foregroundStyle(glyph)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: scale.side, height: scale.side)
        .background { Circle().fill(fill) }
        .contentShape(.circle)
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityLabel(label)
  }

  private var glyph: Color {
    guard isEnabled else { return Ink.disabledText }
    switch style {
    case .quiet: return Ink.text
    case .honey: return Ink.heroInk
    }
  }

  private var fill: AnyShapeStyle {
    guard isEnabled else { return AnyShapeStyle(Ink.disabledFill) }
    switch style {
    case .quiet: return AnyShapeStyle(Ink.well)
    case .honey: return Ink.accentFace
    }
  }
}

#Preview("Round button") {
  BothSchemes {
    VStack(spacing: Space.section) {
      Card {
        HStack(spacing: Space.m) {
          RoundButton(symbol: "plus", label: "Add", style: .honey) {}
          RoundButton(symbol: "arrow.uturn.backward", label: "Undo") {}
          RoundButton(symbol: "checkmark", label: "Added") {}.disabled(true)
        }
      }
      HStack(spacing: Space.xl) {
        RoundButton(symbol: "xmark", label: "Pass", scale: .large) {}
        RoundButton(symbol: "heart.fill", label: "Love", style: .honey, scale: .large) {}
      }
    }
    .padding(Space.gutter)
  }
}
