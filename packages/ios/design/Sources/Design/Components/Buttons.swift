import SwiftUI

/// `Ink.heroInk` text, since white on honey is too faint to read.
public struct PrimaryButtonStyle: ButtonStyle {
  var fullWidth: Bool
  @Environment(\.isEnabled) private var isEnabled

  public init(fullWidth: Bool = true) { self.fullWidth = fullWidth }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.ourioHeadline)
      .foregroundStyle(isEnabled ? Ink.heroInk : Ink.disabledText)
      .padding(.horizontal, Space.xl)
      .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Size.button)
      .background(isEnabled ? Ink.accentFace : AnyShapeStyle(Ink.disabledFill), in: .capsule)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(Motion.spring(0.2), value: configuration.isPressed)
  }
}

public struct SecondaryButtonStyle: ButtonStyle {
  var fullWidth: Bool
  @Environment(\.isEnabled) private var isEnabled

  public init(fullWidth: Bool = true) { self.fullWidth = fullWidth }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.ourioHeadline)
      .foregroundStyle(isEnabled ? Ink.accentText : Ink.disabledText)
      .padding(.horizontal, Space.xl)
      .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Size.button)
      .background(isEnabled ? Ink.surfaceRaised : Ink.disabledFill, in: .capsule)
      .overlay {
        if isEnabled { Capsule().strokeBorder(Ink.accentText.opacity(0.45), lineWidth: 1) }
      }
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(Motion.spring(0.2), value: configuration.isPressed)
  }
}

/// Commits something, so a tap plays `Haptic.confirm`.
public struct PrimaryButton: View {
  let title: String
  let symbol: String?
  let fullWidth: Bool
  let action: () -> Void
  @Environment(\.haptics) private var haptics

  public init(
    _ title: String, symbol: String? = nil, fullWidth: Bool = true, action: @escaping () -> Void
  ) {
    self.title = title
    self.symbol = symbol
    self.fullWidth = fullWidth
    self.action = action
  }

  public var body: some View {
    Button {
      haptics.play(.confirm)
      action()
    } label: {
      ButtonLabel(title: title, symbol: symbol)
    }
    .buttonStyle(PrimaryButtonStyle(fullWidth: fullWidth))
  }
}

public struct SecondaryButton: View {
  public enum Style: Sendable {
    /// A capsule with a honey rim: an action of its own, or one of two equal choices.
    case outlined
    /// Honey text alone: the way out next to a primary (skip, later, not now).
    case quiet
  }

  let title: String
  let symbol: String?
  let fullWidth: Bool
  let style: Style
  let action: () -> Void

  public init(
    _ title: String, symbol: String? = nil, fullWidth: Bool = true, style: Style = .outlined,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.symbol = symbol
    self.fullWidth = fullWidth
    self.style = style
    self.action = action
  }

  @ViewBuilder public var body: some View {
    let button = Button(action: action) { ButtonLabel(title: title, symbol: symbol) }
    switch style {
    case .outlined: button.buttonStyle(SecondaryButtonStyle(fullWidth: fullWidth))
    case .quiet: button.buttonStyle(QuietButtonStyle())
    }
  }
}

private struct ButtonLabel: View {
  let title: String
  let symbol: String?

  var body: some View {
    HStack(spacing: Space.s) {
      if let symbol { Image(systemName: symbol) }
      Text(title)
    }
  }
}

public struct GlassIconButton<Content: View>: View {
  public enum Badge: Equatable, Sendable {
    case none
    case dot
    case count(Int)
  }

  let label: String
  let badge: Badge
  let action: () -> Void
  let content: Content

  public init(
    label: String, badge: Badge = .none, action: @escaping () -> Void,
    @ViewBuilder content: () -> Content
  ) {
    self.label = label
    self.badge = badge
    self.action = action
    self.content = content()
  }

  public var body: some View {
    Button(action: action) {
      content
        .frame(width: Size.control, height: Size.control)
        .glass(.circle, role: .control)
        .contentShape(.circle)
        .glassControlBadge(shown: badge != .none) { badgeView }
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
    .accessibilityValue(badge.spoken)
  }

  @ViewBuilder private var badgeView: some View {
    switch badge {
    case .none:
      EmptyView()
    case .dot:
      Color.clear
        .frame(width: 10, height: 10)
        .glassBadge(.blushPink)
        .offset(x: -3, y: 3)
    case .count(let count):
      Text(count > 9 ? "9+" : "\(count)")
        .font(.ourioMicro.monospacedDigit())
        .padding(.horizontal, 5)
        .frame(minWidth: 18, minHeight: 18)
        .glassBadge(.blushPink)
        .offset(x: GlassMetrics.badgeOverhang, y: -GlassMetrics.badgeOverhang)
    }
  }
}

extension GlassIconButton.Badge {
  fileprivate var spoken: String {
    switch self {
    case .none, .dot: ""
    case .count(let count): count > 0 ? "\(count) unread" : ""
    }
  }
}

/// The confirm of a panel over the room (Decorate): the honey checkmark of a sheet's toolbar, as a glass
/// control of the header's size. Never "Done" in words (design-system rule 3).
public struct GlassConfirmButton: View {
  let label: String
  let action: () -> Void

  public init(label: String = "Done", action: @escaping () -> Void) {
    self.label = label
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      Image(systemName: "checkmark")
        .font(.body.weight(.semibold))
        .imageScale(.large)
        .foregroundStyle(Ink.heroInk)
        .frame(width: Size.control, height: Size.control)
        .glass(.circle, tint: .honey, interactive: true)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}

/// A glass control of the header's size that opens the system menu of `items`: the place for an
/// action too rare or too heavy to stand on a panel as a button (Reset room).
public struct GlassIconMenu<Items: View>: View {
  let symbol: String
  let label: String
  let items: Items

  public init(symbol: String = "ellipsis", label: String, @ViewBuilder items: () -> Items) {
    self.symbol = symbol
    self.label = label
    self.items = items()
  }

  public var body: some View {
    Menu {
      items
    } label: {
      GlassSymbol(name: symbol)
        .frame(width: Size.control, height: Size.control)
        // As on `GlassMenuButton`: glass that took the touch would swallow the tap over the room.
        .background { Color.clear.glass(.circle, role: .control).allowsHitTesting(false) }
        .contentShape(.circle)
    }
    .menuIndicator(.hidden)
    .menuStyle(.button)
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}

extension GlassIconButton where Content == GlassSymbol {
  public init(symbol: String, label: String, badge: Badge = .none, action: @escaping () -> Void) {
    self.init(label: label, badge: badge, action: action) { GlassSymbol(name: symbol) }
  }
}

/// A text style, not a drawn size, so it is rasterised at the screen's scale.
public struct GlassSymbol: View {
  let name: String

  public init(name: String) { self.name = name }

  public var body: some View {
    Image(systemName: name)
      .font(
        Look.current == .dusk
          ? .system(.body, design: .rounded, weight: .semibold) : .body.weight(.semibold)
      )
      .imageScale(.large)
      .foregroundStyle(Ink.glassGlyph)
  }
}

/// A deal shows the old price struck through after the new one.
public struct PriceButton: View {
  let price: Int
  let was: Int?
  let label: String?
  let hint: String?
  let action: () -> Void

  public init(
    _ price: Int, was: Int? = nil, label: String? = nil, hint: String? = nil,
    action: @escaping () -> Void
  ) {
    self.price = price
    self.was = was
    self.label = label
    self.hint = hint
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(alignment: .firstTextBaseline, spacing: Space.xs + 1) {
        CoinIcon(size: 16, relativeTo: .subheadline)
          .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
        Text(price, format: .number)
          .monospacedDigit()
        if let was {
          Text(was, format: .number)
            .font(.ourioCaption.monospacedDigit())
            .strikethrough()
            .opacity(0.7)
        }
      }
      .fixedSize()
      .font(.ourioCallout.weight(.bold))
      .foregroundStyle(Ink.heroInk)
      .padding(.horizontal, Space.m)
      .frame(minHeight: Size.pill)
      .background(Ink.accentFace, in: .capsule)
      .frame(minHeight: Size.control)
      .contentShape(.rect)
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityLabel(label ?? was.map { "\(price) coins, was \($0)" } ?? "\(price) coins")
    .accessibilityHint(hint ?? "")
  }
}

/// Every "Try again" after a load or a send failed: the secondary capsule under an `EmptyState` or
/// in a card, or `compact` at a row's trailing edge, the height of a `PriceButton`.
public struct RetryButton: View {
  let title: String
  let compact: Bool
  let action: () -> Void

  public init(_ title: String = "Try again", compact: Bool = false, action: @escaping () -> Void) {
    self.title = title
    self.compact = compact
    self.action = action
  }

  public var body: some View {
    if compact {
      PillButton(title, symbol: "arrow.clockwise", action: action)
    } else {
      SecondaryButton(title, symbol: "arrow.clockwise", fullWidth: false, action: action)
    }
  }
}

/// The secondary action in a tight slot, beside or instead of a `PriceButton` and at its height:
/// Place on an owned item, a compact retry in a row.
public struct PillButton: View {
  public enum Style: Sendable {
    /// Honey words in a capsule with a honey rim.
    case outlined
    /// The text colour on a raised capsule, no rim: one of several lesser actions beside an
    /// outlined or honey one, so the screen keeps one accent.
    case quiet
  }

  let title: String
  let symbol: String?
  let fullWidth: Bool
  let style: Style
  let action: () -> Void

  /// `fullWidth` fills its cell, so pills in a grid come out the same width.
  public init(
    _ title: String, symbol: String? = nil, fullWidth: Bool = false, style: Style = .outlined,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.symbol = symbol
    self.fullWidth = fullWidth
    self.style = style
    self.action = action
  }

  public var body: some View {
    Button(action: action) { ButtonLabel(title: title, symbol: symbol) }
      .buttonStyle(PillButtonStyle(fullWidth: fullWidth, style: style))
  }
}

public struct PillButtonStyle: ButtonStyle {
  var fullWidth: Bool
  var style: PillButton.Style
  @Environment(\.isEnabled) private var isEnabled

  public init(fullWidth: Bool = false, style: PillButton.Style = .outlined) {
    self.fullWidth = fullWidth
    self.style = style
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .modifier(PillFace(look: look, fills: fullWidth))
      .frame(minHeight: Size.control)
      .contentShape(.rect)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(Motion.spring(0.2), value: configuration.isPressed)
  }

  private var look: PillFace.Look {
    guard isEnabled else { return .disabled }
    switch style {
    case .outlined: return .outlined
    case .quiet: return .quiet
    }
  }
}

/// A button with words on the room's glass, for a panel that floats over the room (Decorate): the
/// same system glass as the header's controls, with no outline of its own. `prominent` is the
/// panel's one main action, honey glass like the "+".
public struct GlassPillButton: View {
  let title: String
  let symbol: String?
  let prominent: Bool
  let fullWidth: Bool
  let action: () -> Void

  /// `fullWidth` fills its cell, so buttons in a grid come out the same width.
  public init(
    _ title: String, symbol: String? = nil, prominent: Bool = false, fullWidth: Bool = false,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.symbol = symbol
    self.prominent = prominent
    self.fullWidth = fullWidth
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      ButtonLabel(title: title, symbol: symbol)
        .font(.ourioCallout.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(prominent ? Ink.heroInk : Ink.glassGlyph)
        .padding(.horizontal, Space.l)
        .frame(maxWidth: fullWidth ? .infinity : nil)
        .frame(height: Size.control)
        // Behind the label and out of the touch, as on `GlassMenuButton`: over the RealityKit
        // room a glass view on the control swallows the tap.
        .background { face.allowsHitTesting(false) }
        .contentShape(.capsule)
    }
    .buttonStyle(PressScaleStyle())
  }

  @ViewBuilder private var face: some View {
    if prominent {
      Color.clear.glass(.capsule, tint: .honey)
    } else {
      Color.clear.glass(.capsule, role: .control)
    }
  }
}

struct PillFace: ViewModifier {
  enum Look { case outlined, quiet, disabled }

  let look: Look
  let fills: Bool

  func body(content: Content) -> some View {
    content
      .font(.ourioCallout.weight(.semibold))
      .foregroundStyle(ink)
      .padding(.horizontal, Space.m)
      .frame(maxWidth: fills ? .infinity : nil, minHeight: Size.pill)
      .background(fill, in: .capsule)
      .overlay {
        if look == .outlined { Capsule().strokeBorder(Ink.accentText.opacity(0.45), lineWidth: 1) }
      }
  }

  private var ink: Color {
    switch look {
    case .outlined: Ink.accentText
    case .quiet: Ink.text
    case .disabled: Ink.disabledText
    }
  }

  private var fill: AnyShapeStyle {
    switch look {
    case .outlined, .quiet: AnyShapeStyle(Ink.surfaceRaised)
    case .disabled: AnyShapeStyle(Ink.disabledFill)
    }
  }
}

/// A button that is on or off, like Love or Pin to wall, or one of a row of choices: a capsule the
/// height of `PrimaryButton`, washed with `tint` while on.
public struct ToggleButtonStyle: ButtonStyle {
  public static let washOpacity = 0.22

  let isOn: Bool
  let tint: Color
  @Environment(\.isEnabled) private var isEnabled

  public init(isOn: Bool, tint: Color = .honey) {
    self.isOn = isOn
    self.tint = tint
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.ourioCallout.weight(.semibold))
      .foregroundStyle(isEnabled ? Ink.text : Ink.disabledText)
      .padding(.horizontal, Space.m)
      .frame(maxWidth: .infinity, minHeight: Size.button)
      .background(
        isEnabled ? (isOn ? tint.opacity(Self.washOpacity) : Ink.surfaceRaised) : Ink.disabledFill,
        in: .capsule
      )
      .contentShape(.capsule)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(Motion.spring(0.2), value: configuration.isPressed)
      .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}

/// A whole row in a `GroupedSection` or a list that opens something: the row lights up while
/// pressed instead of shrinking, so its edges stay level with its neighbours.
public struct RowButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(.rect)
      .background(Ink.surfaceRaised.opacity(configuration.isPressed ? 1 : 0))
      .animation(Motion.fade(), value: configuration.isPressed)
  }
}

#Preview("Buttons") {
  ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
    VStack(spacing: Space.m) {
      PrimaryButton("Share with Alex") {}
      PrimaryButton("Pick how you feel") {}.disabled(true)
      SecondaryButton("Place", symbol: "mappin") {}
      SecondaryButton("Place", symbol: "mappin") {}.disabled(true)
      HStack {
        Button("Loved", systemImage: "heart.fill") {}.buttonStyle(
          ToggleButtonStyle(isOn: true, tint: .blushPink))
        Button("Pin to wall", systemImage: "pin") {}.buttonStyle(ToggleButtonStyle(isOn: false))
      }
      HStack {
        RetryButton {}
        RetryButton(compact: true) {}
      }
      HStack {
        GlassIconButton(symbol: "face.smiling", label: "How are you?") {}
        GlassIconButton(symbol: "tray", label: "Inbox", badge: .count(3)) {}
        GlassIconMenu(label: "More") { Button("Reset room", role: .destructive) {} }
        GlassConfirmButton {}
        PriceButton(120) {}
        PillButton("Place", symbol: "mappin") {}
      }
      HStack(spacing: Space.s) {
        PillButton("Rotate", symbol: "rotate.right", fullWidth: true) {}
        PillButton("45°", symbol: "rotate.right", fullWidth: true) {}
      }
      HStack(spacing: Space.s) {
        GlassPillButton("Store", symbol: "tray.and.arrow.down", fullWidth: true) {}
        GlassPillButton("Done", prominent: true, fullWidth: true) {}
      }
    }
    .padding(Space.gutter)
    .background(Ink.screen)
    .environment(\.colorScheme, scheme)
  }
}
