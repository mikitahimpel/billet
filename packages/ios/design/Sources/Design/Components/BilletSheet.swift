import QuartzCore
import SwiftUI

/// What a `BilletSheet` stands on: the screen colour, or glass over whatever is behind.
public enum SheetGroundStyle: Sendable {
  case opaque
  case glass
}

extension EnvironmentValues {
  @Entry public var sheetGround: SheetGroundStyle = .opaque
}

public enum SheetSize: Sendable {
  /// As tall as its content, and `.large` too when the content outgrows the screen.
  case fit
  case medium
  case large
  /// Opens at medium and drags up to large.
  case mediumLarge
}

/// Where a `BilletSheet` puts content shorter than the sheet.
public enum SheetAlignment: Sendable {
  case top
  /// Centred in the space left over: a waiting, empty or finished state.
  case center
}

/// Close sits trailing; with `onConfirm` a honey checkmark takes that edge and close moves leading.
/// A sheet's own toolbar items go on the content: a `.toolbar` on the `BilletSheet` itself sits
/// outside its navigation stack and is never drawn. `primary:` and `secondary:` pin the sheet's
/// actions at its bottom edge, where the content scrolls under them.
public struct BilletSheet<Content: View, Actions: View>: View {
  enum ClosePlacement: Equatable {
    case leading
    case trailing

    init(confirms: Bool) { self = confirms ? .leading : .trailing }
  }

  let title: String
  let subtitle: String?
  let hasChanges: Bool?
  let size: SheetSize
  let scrolls: Bool
  let alignment: SheetAlignment
  let confirm: (action: () -> Void, isEnabled: Bool)?
  let content: Content
  let actions: Actions

  @Environment(\.dismiss) private var dismiss
  @Environment(\.sheetGround) private var ground
  @State private var fitHeight: CGFloat = 0
  @State private var actionsHeight: CGFloat = 0
  /// The scroll view's height inside its bars, which centred content fills.
  @State private var viewport: CGFloat = 0
  /// The tallest this sheet has been: its large height, which the first layout (large alone) reaches.
  @State private var tallest: CGFloat = 0
  @State private var askingToDiscard = false
  /// A page pushed with `expandsSheet()` took the sheet to full height, until the root shows again.
  @State private var expanded = false
  /// When this sheet's body first ran, for `FrameTimings`.
  @State private var opened = CACurrentMediaTime()

  init(
    _ title: String, subtitle: String?, size: SheetSize, scrolls: Bool, alignment: SheetAlignment,
    hasChanges: Bool?, onConfirm: (() -> Void)?, canConfirm: Bool, content: Content,
    actions: Actions
  ) {
    self.title = title
    self.subtitle = subtitle
    self.hasChanges = hasChanges
    self.size = size
    self.scrolls = scrolls
    self.alignment = alignment
    self.confirm = onConfirm.map { ($0, canConfirm) }
    self.content = content
    self.actions = actions
  }

  public var body: some View {
    #if canImport(UIKit)
      // Before the stack makes its bar, which takes the fonts it finds then.
      let _ = NavigationBarStyle.apply()
    #endif
    NavigationStack {
      body(of: content)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(ground == .glass ? Color.clear : Ink.screen)
        .navigationTitle(subtitle == nil ? title : "")
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar }
        // Back at the root from a page that expanded the sheet: a fitted sheet would otherwise stay
        // at full height with its few rows at the top.
        .onAppear(perform: collapse)
        .confirmationDialog(
          "Discard changes?", isPresented: $askingToDiscard, titleVisibility: .visible
        ) {
          Button("Discard changes", role: .destructive) { dismiss() }
          Button("Keep editing", role: .cancel) {}
        }
    }
    .onGeometryChange(for: CGFloat.self) {
      $0.size.height + $0.safeAreaInsets.top
    } action: {
      tallest = max(tallest, ceil($0))
    }
    #if canImport(UIKit)
      .onAppear { FrameTimings.sheetAppeared(title, body: opened) }
    #endif
    // On the stack, not its root, so the pages pushed onto it get it too.
    .environment(\.expandSheet, SheetExpansion { expand() })
    .interactiveDismissDisabled(hasChanges ?? false)
    .tint(.honey)
    .presentationDetents(detents)
    .presentationDragIndicator(Look.current == .dusk ? .hidden : .visible)
    .overlay(alignment: .top) { grabber }
    .presentationBackground { groundView }
  }

  /// Dusk draws its own grabber, warm like the rest of the chrome; Classic keeps the system's grey one.
  @ViewBuilder private var grabber: some View {
    if Look.current == .dusk {
      Capsule()
        .fill(Ink.selectionRim)
        .frame(width: 36, height: 5)
        .padding(.top, 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }

  @ViewBuilder private var groundView: some View {
    if ground == .glass {
      Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
    } else {
      Ink.screen.ignoresSafeArea()
    }
  }

  @ViewBuilder private func body(of content: Content) -> some View {
    if scrolls {
      ScrollView {
        content
          .padding(.horizontal, Space.gutter)
          .padding(.vertical, Space.l)
          .onGeometryChange(for: CGFloat.self) {
            $0.size.height
          } action: {
            fitHeight = ceil($0)
          }
          .frame(
            maxWidth: .infinity, minHeight: alignment == .center ? viewport : nil,
            alignment: alignment == .center ? .center : .top)
      }
      .onScrollGeometryChange(for: CGFloat.self) {
        $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom
      } action: { _, height in
        viewport = max(0, height)
      }
      // The viewport above is only measured once the scroll geometry changes, which a page shown
      // fresh in a new sheet may never do; this centres short content from the first frame.
      .defaultScrollAnchor(alignment == .center ? .center : .top, for: .alignment)
      .scrollBounceBehavior(.basedOnSize)
      .scrollIndicators(.hidden)
      .scrollDismissesKeyboard(.interactively)
      .ourioScrollEdges()
      .modifier(ActionsBar(actions: actions, height: $actionsHeight))
    } else {
      content
        .modifier(ActionsBar(actions: actions, height: $actionsHeight))
    }
  }

  private func expand() {
    withAnimation(Motion.spring(0.3)) { expanded = true }
  }

  private func collapse() {
    guard expanded else { return }
    withAnimation(Motion.spring(0.3)) { expanded = false }
  }

  /// Once a page has asked for full height, large is the only detent, so the sheet goes there. So it
  /// is for content that fills the screen: a height detent as tall as large (or taller) makes the system
  /// keep the sheet an inset card even at full height, with the room showing at its sides.
  private var detents: Set<PresentationDetent> {
    if expanded { return [.large] }
    return switch size {
    case .fit where scrolls && fitHeight > 0 && fitted < tallest - Self.nearLarge:
      [.height(fitted), .large]
    case .fit, .large: [.large]
    case .medium: [.medium]
    case .mediumLarge: [.medium, .large]
    }
  }

  private var fitted: CGFloat { fitHeight + actionsHeight + Self.chrome }

  /// A fit detent closer to large than this is no step worth having, and reads as large to the system.
  private static var nearLarge: CGFloat { 120 }

  /// The navigation bar and the home indicator around the content of a fitted sheet.
  private static var chrome: CGFloat { 56 + 34 }

  private func close() {
    if hasChanges == true { askingToDiscard = true } else { dismiss() }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    if let subtitle {
      ToolbarItem(placement: .principal) { SheetSubtitle(title: title, subtitle: subtitle) }
    }
    switch ClosePlacement(confirms: confirm != nil) {
    case .leading:
      ToolbarItem(placement: .cancellationAction) { CloseButton(action: close) }
    case .trailing:
      ToolbarItem(placement: .primaryAction) { CloseButton(action: close) }
    }
    if let confirm {
      ToolbarItem(placement: .confirmationAction) {
        ConfirmButton(action: confirm.action).disabled(!confirm.isEnabled || hasChanges == false)
      }
    }
  }
}

extension BilletSheet where Actions == EmptyView {
  /// - Parameters:
  ///   - scrolls: Pass false for content that is a `List` or a scroll view itself.
  ///   - hasChanges: False disables confirm; true makes close ask first and blocks swipe-down.
  public init(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    alignment: SheetAlignment = .top, hasChanges: Bool? = nil, onConfirm: (() -> Void)? = nil,
    canConfirm: Bool = true, @ViewBuilder content: () -> Content
  ) {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, alignment: alignment,
      hasChanges: hasChanges, onConfirm: onConfirm, canConfirm: canConfirm, content: content(),
      actions: EmptyView())
  }
}

extension BilletSheet {
  /// A sheet whose actions sit at its bottom edge: `primary` last, `secondary` above it and quieter
  /// (`SecondaryButton(style: .quiet)` beside a primary). Such a sheet never confirms in the bar.
  public init<Primary: View, Secondary: View>(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    alignment: SheetAlignment = .top, @ViewBuilder content: () -> Content,
    @ViewBuilder primary: () -> Primary, @ViewBuilder secondary: () -> Secondary
  ) where Actions == ActionSlot<Primary, Secondary> {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, alignment: alignment,
      hasChanges: nil, onConfirm: nil, canConfirm: true, content: content(),
      actions: ActionSlot(primary: primary, secondary: secondary))
  }

  public init<Primary: View>(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    alignment: SheetAlignment = .top, @ViewBuilder content: () -> Content,
    @ViewBuilder primary: () -> Primary
  ) where Actions == ActionSlot<Primary, EmptyView> {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, alignment: alignment,
      content: content, primary: primary
    ) { EmptyView() }
  }
}

/// The sheet's bottom actions in the safe area bar, measured for a fitted detent; nothing for
/// `EmptyView`.
private struct ActionsBar<Actions: View>: ViewModifier {
  let actions: Actions
  @Binding var height: CGFloat

  func body(content: Content) -> some View {
    if Actions.self == EmptyView.self {
      content
    } else if #available(iOS 26, macOS 26, *) {
      content.safeAreaBar(edge: .bottom, spacing: 0) { measured }
    } else {
      content.safeAreaInset(edge: .bottom, spacing: 0) {
        measured.background { Ink.screen.ignoresSafeArea() }
      }
    }
  }

  private var measured: some View {
    actions.onGeometryChange(for: CGFloat.self) {
      $0.size.height
    } action: {
      height = ceil($0)
    }
  }
}

public struct CloseButton: View {
  let action: () -> Void

  public init(action: @escaping () -> Void) { self.action = action }

  public var body: some View {
    if #available(iOS 26, macOS 26, *) {
      Button(role: .close, action: action)
    } else {
      Button(action: action) { Image(systemName: "xmark") }
        .accessibilityLabel("Close")
    }
  }
}

public struct ConfirmButton: View {
  let action: () -> Void

  public init(action: @escaping () -> Void) { self.action = action }

  public var body: some View {
    if #available(iOS 26, macOS 26, *) {
      Button(role: .confirm, action: action).tint(.honey)
    } else {
      Button(action: action) { Image(systemName: "checkmark") }
        .fontWeight(.semibold)
        .accessibilityLabel("Confirm")
    }
  }
}

struct SheetSubtitle: View {
  let title: String
  let subtitle: String

  var body: some View {
    VStack(spacing: 0) {
      Text(title).font(.ourioHeadline).foregroundStyle(Ink.text)
      Text(subtitle).font(.ourioMicro).foregroundStyle(Ink.textSecondary).monospacedDigit()
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}

/// A pushed screen, or a sheet's content that is not a `BilletSheet`'s own scroll view.
public struct Page<Content: View>: View {
  let content: Content

  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.section) { content }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.l)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.interactively)
    .background(Ink.screen.ignoresSafeArea())
    .tint(.honey)
    .ourioScrollEdges()
  }
}

extension EnvironmentValues {
  @Entry var expandSheet = SheetExpansion {}
}

/// Takes the `BilletSheet` around it to its large detent.
struct SheetExpansion: Sendable {
  let action: @MainActor @Sendable () -> Void

  init(_ action: @escaping @MainActor @Sendable () -> Void) { self.action = action }
}

/// Opens the sheet a page is pushed onto to full height, for a page longer than the sheet it was pushed from.
private struct ExpandsSheet: ViewModifier {
  @Environment(\.expandSheet) private var expandSheet

  func body(content: Content) -> some View {
    content.onAppear { expandSheet.action() }
  }
}

extension View {
  /// On a page pushed inside a `BilletSheet`: the sheet rises to its large detent when the page appears.
  public func expandsSheet() -> some View { modifier(ExpandsSheet()) }
}

extension EnvironmentValues {
  /// False hides the scroll edge effects of `ourioScrollEdges()`, for Labs → Performance.
  @Entry public var softScrollEdges = true
}

extension View {
  /// iOS 26 soft scroll edges; every scroll view uses this, `Page` and `BilletSheet` already do.
  public func ourioScrollEdges() -> some View { modifier(SoftScrollEdges()) }
}

private struct SoftScrollEdges: ViewModifier {
  @Environment(\.softScrollEdges) private var soft

  func body(content: Content) -> some View {
    if #available(iOS 26, macOS 26, *) {
      content
        .scrollEdgeEffectStyle(.soft, for: .top).scrollEdgeEffectStyle(.soft, for: .bottom)
        .scrollEdgeEffectHidden(!soft, for: .all)
    } else {
      content
    }
  }
}

extension View {
  /// Pins `header` (a sheet's chips, search field or subtitle) over the top of this scroll view. The
  /// content starts below it and, scrolled up, fades out under it on the sheet's own ground instead
  /// of meeting its text. Applies `ourioScrollEdges()`.
  public func scrollHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
    modifier(ScrollHeader(header: header()))
  }
}

private struct ScrollHeader<Header: View>: ViewModifier {
  let header: Header
  @Environment(\.sheetGround) private var ground
  /// How far the content has scrolled up under the header, 0 at rest.
  @State private var scrolled: CGFloat = 0

  /// The fade below the header grows in over the first `Space.l` of scrolling: at rest the content
  /// starts right under the header and its first line, a section header or a card, stays sharp.
  private var fade: Double { Double(min(1, max(0, scrolled / Space.l))) }

  func body(content: Content) -> some View {
    if #available(iOS 26, macOS 26, *) {
      // The system's edge effect is not drawn under a bar inside a sheet's navigation stack, so the
      // header carries the sheet's ground itself, up through the title bar and fading out below.
      content
        .ourioScrollEdges()
        // The header's own ground does the fading; the system's soft edge under a bar would also blur the
        // first line below it, a section label, at rest.
        .scrollEdgeEffectHidden(true, for: .top)
        .trackingScrolled($scrolled)
        .safeAreaBar(edge: .top, spacing: 0) {
          header.background { HeaderGround(ground: ground, fade: fade) }
        }
    } else {
      content
        .trackingScrolled($scrolled)
        .safeAreaInset(edge: .top, spacing: 0) {
          header.background { HeaderGround(ground: ground, fade: fade) }
        }
    }
  }
}

extension View {
  fileprivate func trackingScrolled(_ scrolled: Binding<CGFloat>) -> some View {
    onScrollGeometryChange(for: CGFloat.self) { geometry in
      max(0, geometry.contentOffset.y + geometry.contentInsets.top)
    } action: { _, new in
      scrolled.wrappedValue = new
    }
  }
}

/// The sheet's ground behind a pinned header and the title bar above it, fading out over
/// `Space.xl` below the header, so rows scrolled up sink away instead of meeting a line.
private struct HeaderGround: View {
  let ground: SheetGroundStyle
  /// 0 draws the ground only behind the header itself, 1 the whole fade below it.
  let fade: Double

  var body: some View {
    fill
      .mask {
        VStack(spacing: 0) {
          Color.black
          // Mostly gone by halfway, so a row's edge never shows as a sliver under the header.
          LinearGradient(
            stops: [
              .init(color: .black.opacity(fade), location: 0),
              .init(color: .black.opacity(0.7 * fade), location: 0.4),
              .init(color: .clear, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
          )
          .frame(height: Space.xl)
        }
      }
      .padding(.bottom, -Space.xl)
      .ignoresSafeArea(edges: .top)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }

  @ViewBuilder private var fill: some View {
    switch ground {
    case .opaque: Rectangle().fill(Ink.screen)
    case .glass: Rectangle().fill(.ultraThinMaterial)
    }
  }
}

/// What a sheet looks like inside, drawn inline: the Canvas cannot show a presented sheet.
private struct InlineSheet<Content: View>: View {
  let title: String
  let confirms: Bool
  let content: Content

  init(_ title: String, confirms: Bool = false, @ViewBuilder content: () -> Content) {
    self.title = title
    self.confirms = confirms
    self.content = content()
  }

  var body: some View {
    NavigationStack {
      ScrollView { content.padding(Space.gutter) }
        .background(Ink.screen)
        .navigationTitle(title)
        #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
          if confirms {
            ToolbarItem(placement: .cancellationAction) { CloseButton {} }
            ToolbarItem(placement: .confirmationAction) { ConfirmButton {} }
          } else {
            ToolbarItem(placement: .primaryAction) { CloseButton {} }
          }
        }
    }
    .tint(.honey)
  }
}

#Preview("Confirming sheet") {
  BothSchemes {
    InlineSheet("Edit profile", confirms: true) {
      GroupedSection(header: "Name") {
        Row("Mikita", symbol: "person.fill")
        Row("Partner", symbol: "heart.fill", tint: .blushPink)
      }
    }
  }
}

#Preview("Sheet with a pinned header") {
  BothSchemes {
    NavigationStack {
      ScrollView {
        VStack(spacing: Space.m) {
          ForEach(0..<12, id: \.self) { index in
            Card {
              CardHeader("Event \(index + 1)", detail: "In \(index) days", symbol: "calendar")
            }
          }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.s)
      }
      .scrollHeader {
        HStack(spacing: Space.s) {
          FilterChip("Soon", isSelected: true) {}
          FilterChip("Month", isSelected: false) {}
          Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.s)
      }
      .background(Ink.screen)
      .navigationTitle("Calendar")
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
    }
  }
}

#Preview("Informational sheet") {
  BothSchemes {
    InlineSheet("How are you?") {
      VStack(spacing: Space.l) {
        EmptyState(symbol: "face.smiling", title: "Pick a mood", text: "It goes to your partner.")
        PrimaryButton("Share") {}
      }
    }
  }
}
