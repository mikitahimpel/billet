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
