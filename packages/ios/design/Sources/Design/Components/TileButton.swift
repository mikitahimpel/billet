import SwiftUI

/// The one action at the foot of a shop tile, full width and `Size.button` tall: the price to buy,
/// the coins still missing, or the owned and in-room states, which are labels and not buttons.
public struct TileButton: View {
  public enum Face: Equatable {
    case price(Int, was: Int?)
    /// A buy the coins don't cover: the price, and how many are missing for the label.
    case short(missing: Int, price: Int)
    case owned
    /// A piece waiting in the closet: a button that opens the room to place it.
    case place
    /// A piece standing in the room: words, as there is nothing to do; its sheet opens the room.
    case inRoom

    /// How a face is drawn. Every chrome is the same `Size.button` capsule, so the tiles of a row stay
    /// level and read as one kind of button.
    public enum Chrome: Equatable {
      /// Honey: the buy.
      case honey
      /// The raised surface: a buy the coins don't cover yet, or placing an owned piece.
      case raised
      /// Words alone, for a state nothing needs doing about.
      case label
    }

    public var chrome: Chrome {
      switch self {
      case .price: .honey
      case .short, .place: .raised
      case .owned, .inRoom: .label
      }
    }
  }

  let face: Face
  let name: String
  let action: () -> Void

  public init(_ face: Face, name: String, action: @escaping () -> Void) {
    self.face = face
    self.name = name
    self.action = action
  }

  public var body: some View {
    switch face {
    case .price(let price, let was):
      Button(action: action) {
        priceLine(price, was: was)
          .foregroundStyle(Ink.heroInk)
          .modifier(TileCapsule(fill: Color.honey))
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel("\(name), price \(price) coins")
    case .short(let missing, let price):
      // The price stays in view; the lock says the coins don't cover it yet.
      Button(action: action) {
        HStack(spacing: Space.xs) {
          Image(systemName: "lock.fill")
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
          priceLine(price, was: nil)
        }
        .foregroundStyle(Ink.text)
        .modifier(TileCapsule(fill: Ink.surfaceRaised))
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel("\(name), \(price) coins, needs \(missing) more")
      .accessibilityHint("Opens Coins")
    case .owned:
      label("Owned", symbol: "checkmark")
        .accessibilityLabel("\(name), owned")
    case .place:
      Button(action: action) {
        Label("Place", systemImage: "mappin")
          .font(.ourioHeadline)
          .foregroundStyle(Ink.accentText)
          .modifier(TileCapsule(fill: Ink.surfaceRaised))
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel("Place \(name)")
      .accessibilityHint("Opens the room")
    case .inRoom:
      label("In your room", symbol: "checkmark")
        .accessibilityLabel("\(name), in your room")
    }
  }

  private func priceLine(_ price: Int, was: Int?) -> some View {
    HStack(spacing: Space.xs + 1) {
      CoinIcon(size: Size.pill / 2, relativeTo: .headline)
      Text(price, format: .number).monospacedDigit()
      if let was, was > price {
        Text(was, format: .number)
          .font(.ourioCaption.monospacedDigit())
          .strikethrough()
          .opacity(0.7)
      }
    }
    .lineLimit(1)
    .minimumScaleFactor(0.8)
    .font(.ourioHeadline)
  }

  private func label(_ title: String, symbol: String) -> some View {
    Label(title, systemImage: symbol)
      .font(.ourioHeadline)
      .foregroundStyle(Ink.textSecondary)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, minHeight: Size.button)
      .accessibilityElement(children: .ignore)
  }
}

/// A tile's button: one flat capsule, full width, no rim or shadow; only its fill tells a buy from the rest.
private struct TileCapsule<Fill: ShapeStyle>: ViewModifier {
  let fill: Fill

  func body(content: Content) -> some View {
    content
      .padding(.horizontal, Space.m)
      .frame(maxWidth: .infinity, minHeight: Size.button)
      .background(fill, in: .capsule)
      .contentShape(.capsule)
  }
}

#Preview("Tile button") {
  BothSchemes {
    VStack(spacing: Space.m) {
      TileButton(.price(90, was: 120), name: "Lamp") {}
      TileButton(.short(missing: 40, price: 140), name: "Lamp") {}
      TileButton(.owned, name: "Lamp") {}
      TileButton(.place, name: "Lamp") {}
      TileButton(.inRoom, name: "Lamp") {}
    }
    .padding(Space.gutter)
  }
}
