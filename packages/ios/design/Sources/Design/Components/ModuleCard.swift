import SwiftUI

/// A feature's card on the Us tab, one row like a system list's: its art in a well, its name and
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
        artWell
        words
      }
    } else {
      HStack(alignment: .center, spacing: Space.m) {
        artWell
        words
        RowChevron()
      }
    }
  }

  private var artWell: some View {
    art
      .frame(width: ModuleCardMetrics.art, height: ModuleCardMetrics.art)
      .wellSurface()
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
  /// The art well: a card mark ringed by `Space.s`, about as tall as the title and two status lines
  /// beside it, so the row's height is the art's.
  public static let art: CGFloat = Size.cardMark + Space.l
  /// The status's slot: the longest line a module writes fits in two at the larger text sizes.
  public static let statusLines = 2
  /// Stand-in words of a usual length, drawn as bars by the placeholder.
  static let placeholderStatus = "Where the two of you stand on this one."
  static let placeholderStep = "Open it"
}

/// A board in miniature for a card's art: a few lanes, each a letter on its colour and a couple of
/// emoji tiles.
public struct RankBoardThumbnail: View {
  public struct Lane: Identifiable, Sendable {
    public let letter: String
    public let tint: Color
    public let emoji: [String]
    public var id: String { letter }

    public init(_ letter: String, tint: Color, emoji: [String]) {
      self.letter = letter
      self.tint = tint
      self.emoji = emoji
    }
  }

  let lanes: [Lane]

  public init(_ lanes: [Lane]) { self.lanes = lanes }

  public var body: some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      ForEach(lanes) { lane in
        HStack(spacing: Space.xxs) {
          Text(lane.letter)
            .font(.ourioMicro)
            .foregroundStyle(Ink.heroInk)
            .frame(width: Space.l, height: Space.l)
            .background(lane.tint, in: .rect(cornerRadius: Space.xs, style: .continuous))
          ForEach(lane.emoji, id: \.self) { emoji in
            Text(emoji)
              .font(.ourioMicro)
              .frame(width: Space.l, height: Space.l)
              .background(
                lane.tint.opacity(0.32), in: .rect(cornerRadius: Space.xs, style: .continuous))
          }
        }
      }
    }
    .dynamicTypeSize(.large)
    .accessibilityHidden(true)
  }
}

#Preview("Module card") {
  BothSchemes {
    VStack(spacing: Space.m) {
      ModuleCard(
        "Tier lists", status: "Rank twelve things on your own, then compare.", step: "Start",
        open: {}
      ) {
        RankBoardThumbnail([
          .init("S", tint: .honey, emoji: ["🍕", "🍣"]),
          .init("A", tint: .honeyBright, emoji: ["🌮"]),
          .init("B", tint: .sage, emoji: ["🥗", "🍜"]),
        ])
      }
      ModuleCard(
        "Couple quiz", status: "Sam answered. Your turn.", step: "Answer", yourTurn: true,
        open: {}
      ) {
        RowIcon(
          symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink, size: Size.cardMark,
          style: .clay)
      }
      ModuleCard.placeholder("Couple quiz") {
        RowIcon(
          symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink, size: Size.cardMark,
          style: .clay)
      }
    }
    .padding(Space.gutter)
  }
}
