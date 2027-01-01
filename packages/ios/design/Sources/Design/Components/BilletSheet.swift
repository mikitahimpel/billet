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

/// The one sheet template. The title sits in the bar at the same height on every sheet; chips, a
/// subtitle line or a search field go in `header:`, pinned under it at one height too. The content
/// starts at the top under them, and an `EmptyState` that is the whole content is centred between
/// the bar and the actions. `primary:` and `secondary:` pin the actions at the bottom edge, where the
/// content scrolls under them.
///
/// Close sits trailing; with `onConfirm` a honey checkmark takes that edge and close moves leading.
/// A sheet's own toolbar items go on the content: a `.toolbar` on the `BilletSheet` itself sits
/// outside its navigation stack and is never drawn.
public struct BilletSheet<Content: View, Header: View, Actions: View>: View {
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
  let confirm: (action: () -> Void, isEnabled: Bool)?
  let content: Content
  let header: Header
  let actions: Actions

  @Environment(\.dismiss) private var dismiss
  @Environment(\.sheetGround) private var ground
  /// Handed to the first measure of a fitted sheet, so it lays out at this sheet's type size, in its
  /// appearance and language. Only these reach it: a fitted sheet's content reads any model from the
  /// environment as an optional.
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale
  /// The content with its padding, the header, the actions and the bar over them: what a fitted
  /// detent adds up.
  @State private var fitHeight: CGFloat = 0
  /// `firstFit`, kept so the body's later passes before the first layout don't measure again.
  @State private var firstFitCache = FirstFitCache()
  @State private var headerHeight: CGFloat = 0
  @State private var actionsHeight: CGFloat = 0
  @State private var barHeight: CGFloat = 0
  /// The tallest this sheet has been: its large height once it has stood at large.
  @State private var tallest: CGFloat = 0
  @State private var askingToDiscard = false
  /// A page pushed with `expandsSheet()` took the sheet to full height, until the root shows again.
  @State private var expanded = false
  /// The sheet has finished sliding up. Until then it keeps its first measure: on the way the bar
  /// and the content pass through other sizes, and a detent that followed them would cut the slide
  /// short.
  @State private var arrived = false
  /// The person dragged the sheet up to large; until then a fitted sheet stands at its content's
  /// height and a medium one at medium.
  @State private var draggedLarge = false
  /// When this sheet's body first ran, for `FrameTimings`.
  @State private var opened = CACurrentMediaTime()

  init(
    _ title: String, subtitle: String?, size: SheetSize, scrolls: Bool, hasChanges: Bool?,
    onConfirm: (() -> Void)?, canConfirm: Bool, content: Content, header: Header, actions: Actions
  ) {
    self.title = title
    self.subtitle = subtitle
    self.hasChanges = hasChanges
    self.size = size
    self.scrolls = scrolls
    self.confirm = onConfirm.map { ($0, canConfirm) }
    self.content = content
    self.header = header
    self.actions = actions
  }

  public var body: some View {
    #if canImport(UIKit)
      // Before the stack makes its bar, which takes the fonts it finds then.
      let _ = NavigationBarStyle.apply()
    #endif
    NavigationStack {
      body(of: content)
        .onGeometryChange(for: CGFloat.self) {
          $0.safeAreaInsets.top
        } action: {
          barHeight = ceil($0)
          #if canImport(UIKit)
            if arrived, barHeight > 0 { SheetFit.bar = barHeight }
          #endif
        }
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
        .destructiveConfirmation(
          "Discard changes?", action: "Discard changes", isPresented: $askingToDiscard
        ) {
          dismiss()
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
    .task {
      try? await Task.sleep(for: Self.arrival)
      arrived = true
    }
    // On the stack, not its root, so the pages pushed onto it get it too.
    .environment(\.expandSheet, SheetExpansion { expand() })
    .interactiveDismissDisabled(hasChanges ?? false)
    .tint(.honey)
    .presentationDetents(detents, selection: selection)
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
        VStack(spacing: 0) {
          SheetContent(content: content, centresEmptyState: size != .fit)
          secondaryActions
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.pageEdge)
        .onGeometryChange(for: CGFloat.self) {
          $0.size.height
        } action: {
          fitHeight = ceil($0)
        }
        .frame(maxWidth: .infinity, alignment: .top)
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollIndicators(.hidden)
      .scrollDismissesKeyboard(.interactively)
      .modifier(SheetHeaderSlot(header: header, height: $headerHeight))
      .modifier(ActionsBar(actions: actions, height: $actionsHeight, inSystemBar: true))
    } else {
      content
        .modifier(ActionsBar(actions: actions, height: $actionsHeight, inSystemBar: false))
    }
  }

  /// The actions' quieter secondary, last in the content: the system bottom bar holds only the
  /// primary row.
  @ViewBuilder private var secondaryActions: some View {
    if #available(iOS 26, macOS 26, *), Actions.self != EmptyView.self {
      actions
        .environment(\.actionsInSystemBar, true)
        .environment(\.actionSlotPart, .secondary)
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
    switch size {
    case .fit where scrolls: return fitDetent.map { [$0, .large] } ?? [.large]
    case .fit, .large: return [.large]
    case .medium: return [.medium]
    case .mediumLarge: return [.medium, .large]
    }
  }

  /// A fitted sheet's height, nil when its content would fill the screen anyway. The measure on
  /// screen replaces the first one off screen as soon as it lands.
  private var fitDetent: PresentationDetent? {
    let first = firstFit
    let height = fitHeight > 0 && (arrived || first == 0) ? fitted : first
    // A sheet that opened at its fitted height has only been that tall: the window says how tall
    // large is until the sheet has been there.
    #if canImport(UIKit)
      let large = max(tallest, SheetFit.largeHeight)
    #else
      let large = tallest
    #endif
    let fits = large == 0 || height < large - Self.nearLarge
    return height > 0 && fits ? .height(height) : nil
  }

  /// Held on the fitted height as it is measured again: a height detent that left the set
  /// unselected would send the sheet to large.
  private var selection: Binding<PresentationDetent> {
    Binding {
      if expanded || draggedLarge { return .large }
      switch size {
      case .fit where scrolls: return fitDetent ?? .large
      case .fit, .large: return .large
      case .medium, .mediumLarge: return .medium
      }
    } set: { detent in
      draggedLarge = detent == .large
    }
  }

  /// A custom detent's height leaves out the home indicator's inset, which the system adds under it.
  private var fitted: CGFloat { barHeight + headerHeight + fitHeight + actionsHeight }

  /// The fitted height before the sheet has laid out once, measured off screen from the same parts.
  /// A sheet that opened at large and then shrank to its content would carry its bottom actions
  /// in below the screen's edge after the sheet had arrived; measured first, the sheet and its
  /// actions arrive in one movement.
  private var firstFit: CGFloat {
    if let height = firstFitCache.height { return height }
    #if canImport(UIKit)
      let parts = VStack(spacing: 0) {
        if Header.self != EmptyView.self {
          VStack(alignment: .leading, spacing: SheetHeaderMetrics.spacing) { header }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, SheetHeaderMetrics.bottom)
        }
        SheetContent(content: content, centresEmptyState: false)
          .padding(.horizontal, Space.gutter)
          .padding(.vertical, Space.pageEdge)
          .frame(maxWidth: .infinity, alignment: .top)
        actions
      }
      .environment(\.dynamicTypeSize, typeSize)
      .environment(\.colorScheme, colorScheme)
      .environment(\.locale, locale)
      .environment(\.sheetMeasuring, true)
      let height = SheetFit.bar + SheetFit.height(of: parts)
    #else
      let height: CGFloat = 0
    #endif
    firstFitCache.height = height
    return height
  }

  /// How long a sheet takes to slide up: the system's presentation spring, with room to settle.
  private static var arrival: Duration { .milliseconds(600) }

  /// A fitted detent this close to large reads as large: the system would keep it an inset card.
  private static var nearLarge: CGFloat { Size.control }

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

extension BilletSheet where Header == EmptyView, Actions == EmptyView {
  /// - Parameters:
  ///   - scrolls: Pass false for content that is a `List` or a scroll view itself; it then lays out
  ///     its own header with `.sheetHeader { }`.
  ///   - hasChanges: False disables confirm; true makes close ask first and blocks swipe-down.
  public init(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    hasChanges: Bool? = nil, onConfirm: (() -> Void)? = nil, canConfirm: Bool = true,
    @ViewBuilder content: () -> Content
  ) {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, hasChanges: hasChanges,
      onConfirm: onConfirm, canConfirm: canConfirm, content: content(), header: EmptyView(),
      actions: EmptyView())
  }
}

extension BilletSheet where Actions == EmptyView {
  /// A sheet with chips, a line or a search field pinned under its title: `header` sits at the
  /// gutter, one height on every sheet, and the content scrolls away under it.
  public init(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large,
    hasChanges: Bool? = nil, onConfirm: (() -> Void)? = nil, canConfirm: Bool = true,
    @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header
  ) {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: true, hasChanges: hasChanges,
      onConfirm: onConfirm, canConfirm: canConfirm, content: content(), header: header(),
      actions: EmptyView())
  }
}

extension BilletSheet where Header == EmptyView {
  /// A sheet whose actions sit at its bottom edge: `primary` last, `secondary` above it and quieter
  /// (`SecondaryButton(style: .quiet)` beside a primary). Such a sheet never confirms in the bar.
  public init<Primary: View, Secondary: View>(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    @ViewBuilder content: () -> Content, @ViewBuilder primary: () -> Primary,
    @ViewBuilder secondary: () -> Secondary
  ) where Actions == ActionSlot<Primary, Secondary> {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, hasChanges: nil, onConfirm: nil,
      canConfirm: true, content: content(), header: EmptyView(),
      actions: ActionSlot(primary: primary, secondary: secondary))
  }

  public init<Primary: View>(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large, scrolls: Bool = true,
    @ViewBuilder content: () -> Content, @ViewBuilder primary: () -> Primary
  ) where Actions == ActionSlot<Primary, EmptyView> {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: scrolls, content: content, primary: primary
    ) { EmptyView() }
  }
}

extension BilletSheet {
  /// A pinned header and actions at the bottom edge.
  public init<Primary: View, Secondary: View>(
    _ title: String, subtitle: String? = nil, size: SheetSize = .large,
    @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header,
    @ViewBuilder primary: () -> Primary, @ViewBuilder secondary: () -> Secondary
  ) where Actions == ActionSlot<Primary, Secondary> {
    self.init(
      title, subtitle: subtitle, size: size, scrolls: true, hasChanges: nil, onConfirm: nil,
      canConfirm: true, content: content(), header: header(),
      actions: ActionSlot(primary: primary, secondary: secondary))
  }
}

extension ContainerValues {
  /// Set by `EmptyState` and `centredInSheet()`, so a sheet can tell when the one view it shows
  /// stands centred between its bar and its actions.
  @Entry var isEmptyState = false
}

extension View {
  /// The whole of a sheet's content, such as a game's board, centred between its bar and its
  /// actions as an `EmptyState` is; taller than that, it scrolls from the top.
  public func centredInSheet() -> some View {
    containerValue(\.isEmptyState, true)
  }
}

/// A sheet's content, pinned to the top. An `EmptyState` that is the whole content fills at least
/// the scroll view's visible height inside the padding, so it sits centred between the bar and the
/// actions from the first frame, and scrolls when its text is longer than that.
private struct SheetContent<Content: View>: View {
  let content: Content
  /// False in a fitted sheet, which hugs its content and so centres it already.
  let centresEmptyState: Bool

  var body: some View {
    Group(subviews: content) { subviews in
      if centresEmptyState, subviews.count == 1, let only = subviews.first,
        only.containerValues.isEmptyState
      {
        // The clear layer sets the least height; a taller state at large text grows past it and
        // scrolls instead of being squeezed.
        ZStack {
          Color.clear.containerRelativeFrame(.vertical) { length, _ in
            max(0, length - 2 * Space.pageEdge)
          }
          only
        }
      } else {
        VStack {
          ForEach(subviews) { subview in
            SheetColumn { subview }
          }
        }
      }
    }
  }
}

/// One row of a sheet at the column's width, from the gutter. A row that asks for more (a long
/// badge beside a long price) spills past its own trailing edge; it never widens the column and
/// takes every other row off the gutter with it.
private struct SheetColumn: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let row = subviews.first else { return .zero }
    let size = row.sizeThatFits(proposal)
    guard let width = proposal.width, width.isFinite else { return size }
    return CGSize(width: min(size.width, width), height: size.height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews.first?.place(
      at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: proposal.height))
  }
}

/// The header slot of a sheet that scrolls: the sheet's ground behind the bar either way, and the
/// header, when there is one, pinned at the gutter and measured for a fitted detent.
private struct SheetHeaderSlot<Header: View>: ViewModifier {
  let header: Header
  @Binding var height: CGFloat

  func body(content: Content) -> some View {
    if Header.self == EmptyView.self {
      content.scrollGround()
    } else {
      content.sheetHeader {
        VStack(alignment: .leading, spacing: SheetHeaderMetrics.spacing) { header }
          .onGeometryChange(for: CGFloat.self) {
            $0.size.height
          } action: {
            height = ceil($0) + SheetHeaderMetrics.bottom
          }
      }
    }
  }
}

/// The sheet's bottom actions in the safe area bar, measured for a fitted detent; nothing for
/// `EmptyView`.
private struct ActionsBar<Actions: View>: ViewModifier {
  let actions: Actions
  @Binding var height: CGFloat
  /// False for content that scrolls itself (a `List`): it keeps both rows in a safe area bar, as
  /// it has no end of its own to put the secondary at.
  let inSystemBar: Bool
  @State private var width: CGFloat = 0

  func body(content: Content) -> some View {
    if Actions.self == EmptyView.self {
      content
    } else if #available(iOS 26, macOS 26, *), !inSystemBar {
      content.safeAreaBar(edge: .bottom, spacing: 0) { measured }
    } else if #available(iOS 26, macOS 26, *) {
      // The system's bottom bar, not a safe area bar of ours: under it the system draws its soft
      // scroll edge, which it left out under a `safeAreaBar` in a presented sheet, so the rows read
      // through the buttons. The bar lays its items out at their own width; the actions take the
      // column's.
      content
        .onGeometryChange(for: CGFloat.self) {
          $0.size.width
        } action: {
          width = $0
        }
        .toolbar {
          ToolbarItem(placement: Self.systemBar) {
            barRow
              .environment(\.actionsInSystemBar, true)
              .labelStyle(.titleAndIcon)
              .frame(width: max(0, width - 2 * Space.gutter))
              .onGeometryChange(for: CGFloat.self) {
                $0.size.height
              } action: {
                height = ceil($0)
              }
          }
          .sharedBackgroundVisibility(.hidden)
        }
    } else {
      content.safeAreaInset(edge: .bottom, spacing: 0) {
        measured.background { Ink.screen.ignoresSafeArea() }
      }
    }
  }

  private static var systemBar: ToolbarItemPlacement {
    #if os(iOS)
      .bottomBar
    #else
      .automatic
    #endif
  }

  /// The primary row alone, not the slot round it: stretched to the column inside the bar's item,
  /// `ActionSlot`'s stack took its buttons out of the accessibility tree (VoiceOver found an empty
  /// "Toolbar"), where the row itself stays in it.
  private var barRow: AnyView {
    (actions as? any BarPrimary)?.barPrimary
      ?? AnyView(actions.environment(\.actionSlotPart, .primary))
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
        .padding(.vertical, Space.pageEdge)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.interactively)
    .scrollGround()
    .background(Ink.screen.ignoresSafeArea())
    .tint(.honey)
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
  public func ourioScrollEdges() -> some View { modifier(SoftScrollEdges(ownTop: false)) }

  /// A tab root's scroll edges, under the shared header: `TopEdgeVeil` at the top, which runs below
  /// the header, and the system's soft edge at the bottom.
  public func tabScrollEdges() -> some View {
    modifier(SoftScrollEdges(ownTop: true)).modifier(TopEdgeVeiling())
  }
}

private struct SoftScrollEdges: ViewModifier {
  let ownTop: Bool
  @Environment(\.softScrollEdges) private var soft

  func body(content: Content) -> some View {
    if #available(iOS 26, macOS 26, *) {
      content
        .scrollEdgeEffectStyle(.soft, for: .all)
        .scrollEdgeEffectHidden(!soft, for: .all)
        .scrollEdgeEffectHidden(ownTop, for: .top)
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
    modifier(ScrollHeader(header: header(), clearAtRest: false))
  }

  /// The header slot of a sheet that lays out its own scroll view (`BilletSheet(scrolls: false)`):
  /// chips, a subtitle line or a search field at the gutter, stacked `Space.s` apart, at the same
  /// height under the title as `BilletSheet`'s `header:` on every other sheet. A row that scrolls
  /// sideways is a `ChipRow`, which runs to the screen's edges.
  public func sheetHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
    scrollHeader {
      VStack(alignment: .leading, spacing: SheetHeaderMetrics.spacing) { header() }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, SheetHeaderMetrics.bottom)
    }
  }

  /// The top edge of a sheet or page over this scroll view: on iOS 26 and later the system's soft
  /// edge under the title, with the content running up to the sheet's edge; before, the screen's
  /// ground behind the title once content scrolls under it. `Page` and `BilletSheet` apply it.
  /// Applies `ourioScrollEdges()`.
  public func scrollGround() -> some View {
    modifier(ScrollHeader(header: Color.clear.frame(height: 0), clearAtRest: true))
  }
}

enum SheetHeaderMetrics {
  static let spacing: CGFloat = Space.s
  /// Between the header and where the content starts, which adds `Space.pageEdge` of its own.
  static let bottom: CGFloat = Space.s
}

private struct ScrollHeader<Header: View>: ViewModifier {
  let header: Header
  /// The ground draws nothing until the content scrolls: over a backdrop that isn't the sheet's
  /// colour it would show as a band at rest.
  let clearAtRest: Bool
  @Environment(\.sheetGround) private var ground
  /// How far the content has scrolled up under the header, 0 at rest.
  @State private var scrolled: CGFloat = 0

  /// The fade below the header grows in over the first `Space.l` of scrolling: at rest the content
  /// starts right under the header and its first line, a section header or a card, stays sharp.
  private var fade: Double { Double(min(1, max(0, scrolled / Space.l))) }

  func body(content: Content) -> some View {
    if #available(iOS 26, macOS 26, *), clearAtRest {
      // No header of its own: the content runs up to the sheet's edge under the title and passes under
      // the veil the tabs have. The system's soft edge stops above the bar's lower half, so a row
      // read on between its Back and the title.
      content.modifier(SoftScrollEdges(ownTop: true)).modifier(TopEdgeVeiling())
    } else if #available(iOS 26, macOS 26, *) {
      // A pinned header carries the sheet's ground itself, up through the title bar and fading out
      // below, so the rows never read through its chips or field.
      content
        .ourioScrollEdges()
        // The header's own ground does the fading; the system's soft edge under a bar would also blur the
        // first line below it, a section label, at rest.
        .scrollEdgeEffectHidden(true, for: .top)
        .trackingScrolled($scrolled)
        .safeAreaBar(edge: .top, spacing: 0) {
          header.background { groundView }
        }
    } else {
      content
        .trackingScrolled($scrolled)
        .safeAreaInset(edge: .top, spacing: 0) {
          header.background { groundView }
        }
    }
  }

  private var groundView: some View {
    HeaderGround(ground: ground, fade: fade).opacity(clearAtRest ? fade : 1)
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

/// A box, so the body can keep the first measure without changing state while it runs.
@MainActor private final class FirstFitCache {
  var height: CGFloat?
}

#if canImport(UIKit)
  /// Measures a fitted sheet before it is shown, from the key window's size.
  @MainActor enum SheetFit {
    /// The title bar of a sheet with its grabber, as the last sheet measured it once it had arrived;
    /// the first sheet of a launch uses the height it has on iOS 26 and 27.
    static var bar: CGFloat = 70

    private static var window: UIWindow? {
      let windows = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .filter { $0.activationState == .foregroundActive }
        .flatMap(\.windows)
      return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    /// How tall a sheet at the large detent is: the window less the status bar and the gap the
    /// system leaves above a sheet.
    static var largeHeight: CGFloat {
      guard let window else { return 0 }
      return window.bounds.height - window.safeAreaInsets.top - Space.s
    }

    /// The height `view` takes at the window's width. Laid out off screen: nothing in it appears, so
    /// its `onAppear` and `task` don't run.
    static func height(of view: some View) -> CGFloat {
      guard let width = window?.bounds.width else { return 0 }
      let host = UIHostingController(rootView: view.fixedSize(horizontal: false, vertical: true))
      let size = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
      return ceil(size.height)
    }
  }
#endif

extension EnvironmentValues {
  /// True while a fitted sheet lays its content out off screen to learn its height.
  @Entry public var sheetMeasuring = false
}

/// Content a fitted sheet leaves out of its off-screen measure: a 3D scene or a UIKit view that is
/// costly to make and doesn't change the layout, inside a frame that sets its size.
public struct LeftOutOfMeasure<Content: View>: View {
  let content: Content
  @Environment(\.sheetMeasuring) private var measuring

  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    if !measuring { content }
  }
}
