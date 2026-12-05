import SwiftUI

/// A feature's card on the Us tab: its art in a well, its name, where things stand, and the step it
/// opens to as a small capsule. The whole card is the button, pressed like the tiles above it.
/// `yourTurn` turns the capsule honey when the partner is waiting on this phone.
public struct ModuleCard<Art: View>: View {
  let title: String
  let status: String
  let step: String
  let yourTurn: Bool
  let open: () -> Void
  let art: Art

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  public init(
    _ title: String, status: String, step: String, yourTurn: Bool = false,
    open: @escaping () -> Void, @ViewBuilder art: () -> Art
  ) {
    self.title = title
    self.status = status
    self.step = step
    self.yourTurn = yourTurn
    self.open = open
    self.art = art()
  }

  public var body: some View {
    Button(action: open) {
      layout
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .contentShape(.rect(cornerRadius: Radius.card))
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title), \(status)")
    .accessibilityHint(step)
    .accessibilityAddTraits(.isButton)
  }

  @ViewBuilder private var layout: some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: Space.s) {
        artWell
        words
      }
    } else {
      HStack(spacing: Space.m) {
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

  private var words: some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      Text(title)
        .font(.ourioHeadline)
        .foregroundStyle(Ink.text)
      Text(status)
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      Chip(step, style: yourTurn ? .honey : .quiet)
        .padding(.top, Space.xxs)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

public enum ModuleCardMetrics {
  /// The art well: the size of two tile marks, so a picture reads at a glance beside two lines.
  public static let art: CGFloat = Size.tileMark * 2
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
    }
    .padding(Space.gutter)
  }
}
