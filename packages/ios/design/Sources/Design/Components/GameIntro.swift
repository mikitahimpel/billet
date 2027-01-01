import SwiftUI

/// The first page of a game, a quiz or a tier list, inside a `BilletSheet` whose `primary:` is Play:
/// the art at one size at the top, one line of what to do under it, and an optional detail (a best
/// time, whose turn it is). The art never moves with the length of the line, and the rules are
/// taught by the first move, not a paragraph here.
public struct GameIntro<Art: View, Detail: View>: View {
  let line: String
  let art: Art
  let detail: Detail

  public init(
    _ line: String, @ViewBuilder art: () -> Art, @ViewBuilder detail: () -> Detail
  ) {
    self.line = line
    self.art = art()
    self.detail = detail()
  }

  public var body: some View {
    VStack(spacing: Space.l) {
      art
        .frame(width: GameIntroMetrics.art, height: GameIntroMetrics.art)
        // A picture keeps its size: labels drawn in it would outgrow the square.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
      Text(line)
        .font(.ourioHeadline)
        .foregroundStyle(Ink.text)
        .multilineTextAlignment(.center)
        .reservesLines(GameIntroMetrics.lines)
      detail
    }
    .frame(maxWidth: .infinity)
    .padding(.top, Space.section)
  }
}

extension GameIntro where Detail == EmptyView {
  public init(_ line: String, @ViewBuilder art: () -> Art) {
    self.init(line, art: art) { EmptyView() }
  }
}

public enum GameIntroMetrics {
  /// The art's square on every game's first page: the same spot and size from game to game.
  public static let art: CGFloat = 200
  /// The line keeps room for two, so a shorter one leaves the detail where a longer one would.
  public static let lines = 2
}

/// The highlighted first move: a honey ring that breathes round the one thing to touch, shown
/// until the player has made a first move, so the rules are learnt by playing. On a control use
/// `.firstMoveCue(_:)`; on a board drawn in a `Canvas`, frame a `FirstMoveCue` over the square.
/// Under Reduce Motion the ring stays still.
public struct FirstMoveCue: View {
  public enum Shape: Sendable {
    /// A board's square, rounded like the board's own rings.
    case square
    /// A capsule control: a chip, a key, a pill.
    case capsule
    /// A round piece on a board.
    case circle
  }

  let shape: Shape
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.loopingMotion) private var loopingMotion

  /// Under Reduce Motion, or in a still drawing, the ring holds its resting size.
  private var still: Bool { reduceMotion || !loopingMotion }

  public init(_ shape: Shape = .square) { self.shape = shape }

  public var body: some View {
    ring
      .phaseAnimator([false, true]) { ring, out in
        ring
          .scaleEffect(still ? 1 : out ? FirstMoveCueMetrics.grown : 1)
          .opacity(still || !out ? 1 : FirstMoveCueMetrics.faded)
      } animation: { _ in
        .easeInOut(duration: FirstMoveCueMetrics.breath)
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }

  @ViewBuilder private var ring: some View {
    let style = StrokeStyle(lineWidth: FirstMoveCueMetrics.line)
    switch shape {
    case .square:
      RoundedRectangle(cornerRadius: Space.xs, style: .continuous)
        .strokeBorder(Color.honeyDeep, style: style)
    case .capsule:
      Capsule().strokeBorder(Color.honeyDeep, style: style)
    case .circle:
      Circle().strokeBorder(Color.honeyDeep, style: style)
    }
  }
}

extension View {
  /// A game's own small drawing (two answer slips, two little boards) as its picture: centred on a
  /// card that fills the art's square, so it reads as a picture at `GameIntro`'s or `EmptyState`'s
  /// size instead of a few marks floating in it.
  public func gameArtCard() -> some View {
    padding(CardMetrics.padding)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .cardSurface()
      // A picture keeps its size: labels drawn in it would outgrow the square.
      .dynamicTypeSize(...DynamicTypeSize.large)
  }

  /// Rings this control with the breathing `FirstMoveCue` while `isActive`: the thing to touch
  /// first. The ring sits just outside the control and takes no touch.
  public func firstMoveCue(_ isActive: Bool, shape: FirstMoveCue.Shape = .capsule) -> some View {
    overlay {
      if isActive {
        FirstMoveCue(shape)
          .padding(-FirstMoveCueMetrics.outset)
          .transition(.opacity)
      }
    }
    .animation(Motion.fade(), value: isActive)
  }
}

public enum FirstMoveCueMetrics {
  /// The ring's line: as heavy as a board's picked-square ring.
  public static let line: CGFloat = 2.5
  /// How far the ring stands off a control it surrounds.
  public static let outset: CGFloat = Space.xxs
  /// Seconds for one breath out or in: slow enough to read as an invitation, not an alarm.
  static let breath: Double = 0.8
  static let grown: CGFloat = 1.08
  static let faded: Double = 0.45
}

/// Chips or filters that scroll sideways, in a sheet's header or its content. They rest at the
/// gutter and slide out to the screen's edges, never cut by an invisible line at the gutter.
public struct ChipRow<Content: View>: View {
  let content: Content

  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: Space.s) { content }
    }
    .scrollIndicators(.hidden)
    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    .contentMargins(.horizontal, Space.gutter, for: .scrollContent)
    .padding(.horizontal, -Space.gutter)
  }
}

#Preview("Game intro") {
  BothSchemes {
    NavigationStack {
      VStack(spacing: Space.l) {
        GameIntro("Fill the board together; either of you can play any time.") {
          RowIcon(symbol: "square.grid.3x3.fill", tint: .honey, size: 120, style: .clay)
        } detail: {
          Chip("Best 4:12", style: .quiet)
        }
        HStack(spacing: Space.m) {
          FilterChip("Lamp", symbol: "lamp.table.fill", isSelected: false) {}
            .firstMoveCue(true)
          FirstMoveCue().frame(width: Size.control, height: Size.control)
          FirstMoveCue(.circle).frame(width: Size.control, height: Size.control)
        }
        ChipRow {
          ForEach(["Soon", "Month", "Birthdays", "Trips", "Anniversaries"], id: \.self) {
            FilterChip($0, isSelected: $0 == "Soon") {}
          }
        }
        Spacer(minLength: 0)
        PrimaryButton("Play") {}
      }
      .padding(Space.gutter)
      .background(Ink.screen)
    }
  }
}
