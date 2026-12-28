import SwiftUI

/// Sized to its content; it never fills the space around it. Alone in a `BilletSheet` it is centred
/// between the bar and the actions; inside a list it is one of its items.
public struct EmptyState<Actions: View>: View {
  enum Mark {
    case symbol(String, tint: Color?)
    case art(AnyView)
  }

  let mark: Mark
  let title: String
  let text: String?
  let actions: Actions

  public init(
    symbol: String, title: String, text: String? = nil, tint: Color? = nil,
    @ViewBuilder actions: () -> Actions
  ) {
    self.mark = .symbol(symbol, tint: tint)
    self.title = title
    self.text = text
    self.actions = actions()
  }

  /// With the app's own picture (the cat, a scene) in place of a symbol, `EmptyStateArt.size`
  /// tall.
  public init<Art: View>(
    title: String, text: String? = nil, @ViewBuilder art: () -> Art,
    @ViewBuilder actions: () -> Actions
  ) {
    self.mark = .art(AnyView(art()))
    self.title = title
    self.text = text
    self.actions = actions()
  }

  public var body: some View {
    VStack(spacing: 0) {
      markView
      Text(title)
        .font(.ourioTitle)
        .foregroundStyle(Ink.text)
        .multilineTextAlignment(.center)
        .padding(.top, Space.l)
      if let text {
        Text(text)
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
          .reservesLines(EmptyStateText.reserved)
          .padding(.top, Space.s)
      }
      if Actions.self != EmptyView.self {
        actions
          .padding(.top, Space.section)
      }
    }
    .padding(.horizontal, Space.l)
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .contain)
    .containerValue(\.isEmptyState, true)
  }

  @ViewBuilder private var markView: some View {
    switch mark {
    case .symbol(let symbol, let tint):
      RowIcon(symbol: symbol, tint: tint, size: EmptyStateArt.symbolSize, style: .clay)
    case .art(let art):
      art
        .scaledToFit()
        .frame(width: EmptyStateArt.size, height: EmptyStateArt.size)
        .accessibilityHidden(true)
    }
  }
}

public enum EmptyStateArt {
  /// Big enough to read as a picture, small enough that the words stay above the fold on an SE.
  /// The art always takes this square, so a narrow picture doesn't move the words.
  public static let size: CGFloat = 160
  /// The clay tile of an empty state drawn with a symbol.
  public static let symbolSize: CGFloat = 64
}

enum EmptyStateText {
  /// One line and two take the same room, so the mark stays put whatever the copy.
  static let reserved = 2
}

extension View {
  /// Text that takes at least `lines` lines of room, and more when it needs them, so a short line
  /// leaves what is under or around it where a longer one would.
  func reservesLines(_ lines: Int) -> some View {
    modifier(ReservedLines(lines: lines))
  }
}

private struct ReservedLines: ViewModifier {
  let lines: Int

  func body(content: Content) -> some View {
    content
      .lineLimit(lines...)
      .fixedSize(horizontal: false, vertical: true)
  }
}

extension EmptyState where Actions == EmptyView {
  public init(symbol: String, title: String, text: String? = nil, tint: Color? = nil) {
    self.init(symbol: symbol, title: title, text: text, tint: tint) { EmptyView() }
  }

  public init<Art: View>(title: String, text: String? = nil, @ViewBuilder art: () -> Art) {
    self.init(title: title, text: text, art: art) { EmptyView() }
  }
}

extension EmptyState where Actions == SecondaryButton {
  /// With the one thing to do about it (Invite, Add the first one) as a capsule under the words.
  /// In a sheet with a bottom action slot the action goes there instead, as the sheet's primary.
  public init(
    symbol: String, title: String, text: String? = nil, tint: Color? = nil, action: String,
    actionSymbol: String? = nil, perform: @escaping () -> Void
  ) {
    self.init(symbol: symbol, title: title, text: text, tint: tint) {
      SecondaryButton(action, symbol: actionSymbol, fullWidth: false, action: perform)
    }
  }
}

public struct SectionHeader<Trailing: View>: View {
  let title: String
  let symbol: String?
  let tint: Color?
  let trailing: Trailing
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(
    _ title: String, symbol: String? = nil, tint: Color? = nil,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.title = title
    self.symbol = symbol
    self.tint = tint
    self.trailing = trailing()
  }

  public var body: some View {
    if typeSize.isAccessibilitySize {
      // A word never breaks: the trailing detail takes its own line under the title.
      VStack(alignment: .leading, spacing: Space.xs) {
        heading
        trailing
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
      }
    } else {
      HStack(alignment: .firstTextBaseline, spacing: Space.s) {
        heading
        Spacer(minLength: Space.s)
        trailing
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
      }
    }
  }

  private var heading: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      if let symbol {
        Image(systemName: symbol)
          .font(.ourioCallout.weight(.semibold))
          .foregroundStyle(tint ?? Ink.accentText)
          .accessibilityHidden(true)
      }
      Text(title)
        .font(.ourioHeadline)
        .foregroundStyle(Ink.text)
        .accessibilityAddTraits(.isHeader)
    }
  }
}

extension SectionHeader where Trailing == EmptyView {
  public init(_ title: String, symbol: String? = nil, tint: Color? = nil) {
    self.init(title, symbol: symbol, tint: tint) { EmptyView() }
  }
}

/// Its text is always `Ink.text` or `Ink.heroInk`, so it reads on any tint.
public struct Chip: View {
  public enum Style: Sendable {
    case quiet
    case tinted(Color)
    /// For the one thing worth noticing.
    case honey
  }

  let title: String
  let symbol: String?
  let showsCoin: Bool
  let style: Style
  let fills: Bool

  /// `fills` stretches the capsule to the width it is given, for chips laid side by side on a card so they
  /// line up with its edges; otherwise it hugs its words.
  public init(_ title: String, symbol: String? = nil, style: Style = .quiet, fills: Bool = false) {
    self.title = title
    self.symbol = symbol
    self.showsCoin = false
    self.style = style
    self.fills = fills
  }

  /// A chip for coins: the coin mark where a symbol would be.
  public init(_ title: String, coinStyle style: Style, fills: Bool = false) {
    self.title = title
    self.symbol = nil
    self.showsCoin = true
    self.style = style
    self.fills = fills
  }

  public var body: some View {
    HStack(spacing: Space.xs) {
      if let symbol { Image(systemName: symbol).foregroundStyle(accent) }
      if showsCoin { CoinIcon(size: Space.l, relativeTo: .caption) }
      Text(title)
    }
    .font(.ourioMicro)
    .foregroundStyle(style.isHoney ? Ink.heroInk : Ink.text)
    .padding(.horizontal, Space.s)
    .frame(minHeight: 22)
    .frame(maxWidth: fills ? .infinity : nil)
    .background(fill, in: .capsule)
    .fixedSize(horizontal: !fills, vertical: true)
    // A tag stays a tag: past this it would crowd out the words it labels. VoiceOver reads it whole.
    .dynamicTypeSize(...Chip.largestType)
  }

  static let largestType = DynamicTypeSize.accessibility1

  private var accent: Color {
    switch style {
    case .quiet: Ink.textSecondary
    case .tinted(let tint): tint
    case .honey: Ink.heroInk
    }
  }

  private var fill: Color {
    switch style {
    case .quiet: Ink.surfaceRaised
    case .tinted(let tint): tint.opacity(0.28)
    case .honey: .honey
    }
  }
}

extension Chip.Style {
  fileprivate var isHoney: Bool {
    if case .honey = self { true } else { false }
  }
}

public struct FilterChip: View {
  let title: String
  let symbol: String?
  let isSelected: Bool
  let fullWidth: Bool
  /// The symbol's colour while not selected, for chips that say whose a thing is.
  let tint: Color?
  let action: () -> Void

  /// A title too long for a full-width chip's cell shrinks this far before it is cut.
  static let shrinkFloor = 0.8

  /// `fullWidth` fills its cell, so chips in a grid come out the same width.
  public init(
    _ title: String, symbol: String? = nil, isSelected: Bool, fullWidth: Bool = false,
    tint: Color? = nil, action: @escaping () -> Void
  ) {
    self.title = title
    self.symbol = symbol
    self.isSelected = isSelected
    self.fullWidth = fullWidth
    self.tint = tint
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: Space.xs + 1) {
        if let symbol {
          Image(systemName: symbol)
            .imageScale(.small)
            .foregroundStyle(isSelected ? Ink.heroInk : tint ?? Ink.textSecondary)
        }
        Text(title)
          .lineLimit(fullWidth ? 1 : nil)
          .minimumScaleFactor(fullWidth ? Self.shrinkFloor : 1)
      }
      .font(.ourioCallout)
      .foregroundStyle(isSelected ? Ink.heroInk : Ink.textSecondary)
      .padding(.horizontal, fullWidth ? Space.s : 14)
      .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 34)
      .background(isSelected ? Ink.accentFace : AnyShapeStyle(Ink.surfaceRaised), in: .capsule)
      .frame(minHeight: Size.control)
      .contentShape(.rect)
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

#Preview("Labels") {
  VStack(spacing: Space.l) {
    EmptyState(symbol: "tray", title: "All quiet", text: "Notes and gifts show up here.")
    SectionHeader("Daily deals", symbol: "tag.fill", tint: .honeyDeep) { Text("New at midnight") }
    HStack {
      Chip("Rare", style: .tinted(.teal))
      Chip("-20%", style: .honey)
      Chip("Owned", symbol: "checkmark")
      FilterChip("Today", isSelected: true) {}
      FilterChip("Cats", isSelected: false) {}
      FilterChip("Lamp", symbol: "lamp.table.fill", isSelected: false, tint: .lilac) {}
    }
    HStack(spacing: Space.s) {
      Chip("Brushed", symbol: "paintbrush.fill", fills: true)
      Chip("Coins", coinStyle: .quiet, fills: true)
    }
  }
  .padding(Space.gutter)
  .background(Ink.screen)
}
