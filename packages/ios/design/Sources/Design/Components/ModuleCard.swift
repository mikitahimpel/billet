import SwiftUI

/// A feature's card on the Us tab: its art in a well, its name, where things stand, and the step it
/// opens to as a `StepPill`, drawn as the button it acts as. The whole card is the button, pressed like
/// the tiles above it. `yourTurn` fills the pill with honey when the partner is waiting on this phone.
/// `loading` draws the status and the pill in the loading style while the card's data is out; the card's height is
/// the same in every state, so the tab never moves when the data arrives.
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
      // One top line: the art, the title with its chevron, and under it the status and the step.
      HStack(alignment: .top, spacing: Space.m) {
        artWell
        words
      }
    }
  }

  private var artWell: some View {
    art
      .frame(width: ModuleCardMetrics.art, height: ModuleCardMetrics.art)
      .wellSurface()
  }

  /// The status keeps its natural lines so the step sits right under it; a hidden copy with a two-line
  /// status holds the height, so a one-line status and a two-line one give the card the same height
  /// and the slack falls below the step, not between the words and their action.
  private var words: some View {
    ZStack(alignment: .topLeading) {
      wordsColumn(reservesStatusLines: true)
        .hidden()
        .accessibilityHidden(true)
      wordsColumn(reservesStatusLines: false)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func wordsColumn(reservesStatusLines: Bool) -> some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      HStack(alignment: .firstTextBaseline, spacing: Space.s) {
        Text(title)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .frame(maxWidth: .infinity, alignment: .leading)
        if !dynamicTypeSize.isAccessibilitySize {
          RowChevron()
        }
      }
      Text(status)
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .lineLimit(ModuleCardMetrics.statusLines, reservesSpace: reservesStatusLines)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
        .loadingPlaceholder(loading)
      StepPill(step, prominent: yourTurn)
        .padding(.top, Space.s)
        .loadingPlaceholder(loading)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .animation(Motion.fade(), value: status)
    .animation(Motion.fade(), value: step)
    .animation(Motion.fade(), value: loading)
  }
}

public enum ModuleCardMetrics {
  /// The art well: the size of two tile marks, so a picture reads at a glance beside two lines.
  public static let art: CGFloat = Size.tileMark * 2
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
