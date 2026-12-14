import SwiftUI

/// The parts of a board things are ranked on: a lane's letter block and the tiles moved between
/// lanes. Lanes lay their tiles out `RankMetrics.columns` to a line.
public enum RankMetrics {
  /// Four tiles to a line keep the emoji large and the word readable on an SE.
  public static let columns = 4
  /// How far a tile's word shrinks to stay whole: "Dumplings" fits a five-across tray on a 17e.
  public static let wordShrinkFloor: CGFloat = 0.6
  public static let laneLabelWidth: CGFloat = Size.control
  public static let tileSpacing: CGFloat = Space.s
  /// A tile is a little taller than wide, for the word under the picture.
  public static let tileAspect: CGFloat = 0.82
  /// How much a tile grows when it lifts under the finger.
  public static let liftScale: CGFloat = 1.12
}

/// A lane's letter on a flat block of its colour, as tall as the lane.
public struct LaneLabel: View {
  let letter: String
  let tint: Color

  public init(_ letter: String, tint: Color) {
    self.letter = letter
    self.tint = tint
  }

  public var body: some View {
    Text(letter)
      .font(.ourioTitle)
      .foregroundStyle(Ink.heroInk)
      .frame(width: RankMetrics.laneLabelWidth)
      .frame(maxHeight: .infinity)
      .background(tint, in: .rect(cornerRadius: Radius.inner, style: .continuous))
      .accessibilityHidden(true)
  }
}

/// `resting` sits in a lane or the tray; `picked` waits for a tap on a lane; `lifted` is under the
/// finger; `placeholder` marks where a lifted tile will land.
public enum RankTileMode: Equatable, Sendable {
  case resting
  case picked
  case lifted
  case placeholder
}

/// One thing to rank: its picture over its word.
public struct RankTile<Picture: View>: View {
  let word: String
  let tint: Color?
  let mode: RankTileMode
  let picture: Picture

  public init(
    _ word: String, tint: Color? = nil, mode: RankTileMode = .resting,
    @ViewBuilder picture: () -> Picture
  ) {
    self.word = word
    self.tint = tint
    self.mode = mode
    self.picture = picture()
  }

  /// Text wraps inside a word when the word is wider than the tile, so a single word gets one
  /// line and shrinks instead; only a label of several words may take a second line.
  private var lines: Int {
    word.split(separator: " ").count > 1 ? 2 : 1
  }

  private var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: Radius.inner, style: .continuous)
  }

  public var body: some View {
    VStack(spacing: Space.xxs) {
      picture
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      Text(word)
        .font(.ourioMicro)
        .foregroundStyle(Ink.text)
        .lineLimit(lines)
        .multilineTextAlignment(.center)
        .allowsTightening(true)
        .minimumScaleFactor(RankMetrics.wordShrinkFloor)
    }
    .padding(Space.xs)
    .aspectRatio(RankMetrics.tileAspect, contentMode: .fit)
    .frame(maxWidth: .infinity)
    .background(fill, in: shape)
    .overlay {
      if mode == .picked || mode == .lifted {
        shape.strokeBorder(Color.honey, lineWidth: 2)
      }
    }
    .opacity(mode == .placeholder ? 0.35 : 1)
    .scaleEffect(mode == .lifted ? RankMetrics.liftScale : 1)
    .shadow(color: Ink.heroInk.opacity(mode == .lifted ? 0.3 : 0), radius: Space.s, y: Space.xs)
    .contentShape(shape)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private var fill: Color {
    guard let tint else { return Ink.surfaceRaised }
    return tint.opacity(0.32)
  }
}

extension RankTile where Picture == RankEmoji {
  public init(_ word: String, emoji: String, tint: Color? = nil, mode: RankTileMode = .resting) {
    self.init(word, tint: tint, mode: mode) { RankEmoji(emoji) }
  }
}

extension View {
  /// A lane's ground: a well, washed with the lane's colour and ringed in honey while a lifted
  /// tile is over it.
  public func laneSurface(tint: Color?, highlighted: Bool) -> some View {
    modifier(LaneSurface(tint: tint, highlighted: highlighted))
  }
}

private struct LaneSurface: ViewModifier {
  let tint: Color?
  let highlighted: Bool

  private var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: Radius.inner + Space.xs, style: .continuous)
  }

  func body(content: Content) -> some View {
    content
      .background(Ink.well, in: shape)
      .background {
        if highlighted {
          shape.fill((tint ?? Color.honey).opacity(0.18))
        }
      }
      .overlay {
        if highlighted {
          shape.strokeBorder(Color.honey, lineWidth: 2).allowsHitTesting(false)
        }
      }
      .animation(Motion.fade(), value: highlighted)
  }
}

/// A tile's emoji, as large as the tile lets it be.
public struct RankEmoji: View {
  let emoji: String

  public init(_ emoji: String) { self.emoji = emoji }

  public var body: some View {
    Text(emoji)
      .font(.ourioLargeTitle)
      .minimumScaleFactor(0.4)
      .lineLimit(1)
      .accessibilityHidden(true)
  }
}

#Preview("Rank board") {
  BothSchemes {
    VStack(spacing: Space.s) {
      HStack(alignment: .top, spacing: Space.s) {
        LaneLabel("S", tint: .honey)
        LazyVGrid(
          columns: Array(
            repeating: GridItem(.flexible(), spacing: RankMetrics.tileSpacing),
            count: RankMetrics.columns),
          spacing: RankMetrics.tileSpacing
        ) {
          RankTile("Pizza", emoji: "🍕", tint: .honey)
          RankTile("Breakfast for dinner", emoji: "🥞", tint: .honey, mode: .picked)
          RankTile("Ramen", emoji: "🍜", tint: .honey, mode: .placeholder)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: Space.s) {
        RankTile("Tacos", emoji: "🌮")
        RankTile("Sushi", emoji: "🍣", mode: .lifted)
        RankTile("Soup", emoji: "🥣")
        RankTile("Curry", emoji: "🍛")
      }
    }
    .padding(Space.gutter)
  }
}
