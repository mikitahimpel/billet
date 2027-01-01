import SwiftUI

/// A feature's card on the Us tab, one row like a system list's: its art as a clay tile, its name and
/// where things stand, and a chevron. The whole card is the one button, pressed like the tiles above
/// it; `step` is what a tap does, said to VoiceOver. `yourTurn` draws the status in honey while the
/// partner is waiting on this phone. `loading` draws the status in the loading style while the
/// card's data is out. The card's height is the same in every state and on every module, so the tab
/// never moves when the data arrives and the cards keep one rhythm.
public struct ModuleCard<Art: View>: View {
  let title: String
  let status: String
  let step: String
  let yourTurn: Bool
  let loading: Bool
  let open: () -> Void
  let art: Art

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  public init(
    _ title: String, status: String, step: String, yourTurn: Bool = false, loading: Bool = false,
    open: @escaping () -> Void, @ViewBuilder art: () -> Art
  ) {
    self.title = title
    self.status = status
    self.step = step
    self.yourTurn = yourTurn
    self.loading = loading
    self.open = open
    self.art = art()
  }

  public var body: some View {
    Button(action: open) {
      layout
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .contentShape(.rect(cornerRadius: Radius.card))
    }
    .buttonStyle(PressScaleStyle())
    .disabled(loading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(loading ? "\(title), loading" : "\(title), \(status)")
    .accessibilityHint(loading ? "" : step)
    .accessibilityAddTraits(.isButton)
  }

  /// The card while its feature's first answer is out: the title and art it will have, the words
  /// as bars of the size they will take.
  public static func placeholder(_ title: String, @ViewBuilder art: () -> Art) -> ModuleCard {
    ModuleCard(
      title, status: ModuleCardMetrics.placeholderStatus, step: ModuleCardMetrics.placeholderStep,
      loading: true, open: {}, art: art)
  }

  @ViewBuilder private var layout: some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: Space.s) {
        artTile
        words
      }
    } else {
      HStack(alignment: .center, spacing: Space.m) {
        artTile
        words
        RowChevron()
      }
    }
  }

  /// The art is its own tile (a clay `RowIcon` of `ModuleCardMetrics.art`), never boxed in a well.
  private var artTile: some View {
    art
      .frame(width: ModuleCardMetrics.art, height: ModuleCardMetrics.art)
  }

  /// The status keeps room for both its lines even when it needs one, so every module's card is as
  /// tall as the next and the words stay centred on the art.
  private var words: some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      Text(title)
        .font(.ourioHeadline)
        .foregroundStyle(Ink.text)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      Text(status)
        .font(.ourioCaption)
        .foregroundStyle(yourTurn ? Ink.accentText : Ink.textSecondary)
        .lineLimit(ModuleCardMetrics.statusLines, reservesSpace: true)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
        .loadingPlaceholder(loading)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .animation(Motion.fade(), value: status)
    .animation(Motion.fade(), value: yourTurn)
    .animation(Motion.fade(), value: loading)
  }
}

public enum ModuleCardMetrics {
  /// The art tile: about as tall as the title and two status lines beside it, so the row is as
  /// tall as its art.
  public static let art: CGFloat = Size.button + Space.xs
  /// The status's slot: the longest line a module writes fits in two at the larger text sizes.
  public static let statusLines = 2
  /// Stand-in words of a usual length, drawn as bars by the placeholder.
  static let placeholderStatus = "Where the two of you stand on this one."
  static let placeholderStep = "Open it"
}

/// A board in miniature for a picture: a few lanes, each a letter on its colour and a few cards
/// drawn as plain tiles in its wash. `cell` is the side of a letter and of a card.
public struct RankBoardThumbnail: View {
  public struct Lane: Identifiable, Sendable {
    public let letter: String
    public let tint: Color
    public let cards: Int
    public var id: String { letter }

    public init(_ letter: String, tint: Color, cards: Int) {
      self.letter = letter
      self.tint = tint
      self.cards = cards
    }
  }

  static let washOpacity = 0.32
  static let cornerFraction = 0.25

  let lanes: [Lane]
  let cell: CGFloat

  public init(_ lanes: [Lane], cell: CGFloat = Space.l) {
    self.lanes = lanes
    self.cell = cell
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      ForEach(lanes) { lane in
        HStack(spacing: Space.xxs) {
          Text(lane.letter)
            .font(cell > Space.l ? .ourioCaption.weight(.bold) : .ourioMicro)
            .foregroundStyle(Ink.heroInk)
            .frame(width: cell, height: cell)
            .background(lane.tint, in: tile)
          ForEach(0..<lane.cards, id: \.self) { _ in
            tile
              .fill(lane.tint.opacity(Self.washOpacity))
              .frame(width: cell, height: cell)
          }
        }
      }
    }
    .dynamicTypeSize(.large)
    .accessibilityHidden(true)
  }

  private var tile: RoundedRectangle {
    RoundedRectangle(cornerRadius: cell * Self.cornerFraction, style: .continuous)
  }
}

#Preview("Module card") {
  BothSchemes {
    VStack(spacing: Space.m) {
      ModuleCard(
        "Tier lists", status: "Rank twelve things on your own, then compare.", step: "Start",
        open: {}
      ) {
        RowIcon(
          symbol: "list.number", tint: .honeyBright, size: ModuleCardMetrics.art, style: .clay)
      }
      ModuleCard(
        "Couple quiz", status: "Sam answered. Your turn.", step: "Answer", yourTurn: true,
        open: {}
      ) {
        RowIcon(
          symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink,
          size: ModuleCardMetrics.art,
          style: .clay)
      }
      ModuleCard.placeholder("Couple quiz") {
        RowIcon(
          symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink,
          size: ModuleCardMetrics.art,
          style: .clay)
      }
    }
    .padding(Space.gutter)
  }
}
