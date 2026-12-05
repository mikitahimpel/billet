#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Ranking: the theme, the count placed and the board; "Done" waits in the sheet's action slot
  /// (docs/tier-lists.md#rank).
  struct TiersRankPage: View {
    let model: TiersModel
    let game: TierGame
    let board: TierBoard

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack(alignment: .firstTextBaseline) {
          Text("\(game.theme.emoji) \(game.theme.title)")
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
            .lineLimit(2)
          Spacer(minLength: Space.s)
          Text(TiersCopy.placed(board.placedCount, of: board.cards.count))
            .font(.ourioCaption)
            .monospacedDigit()
            .foregroundStyle(Ink.textSecondary)
        }
        TiersBoard(model: model, board: board)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.m)
      // The whole board stays on one screen; past this size the words would push the lanes off it.
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
  }

  /// The row tints, top first: the design package's own colours in a fixed order.
  enum TierTint {
    static func color(_ row: TierRow) -> Color {
      switch row {
      case .s: .honey
      case .a: .honeyBright
      case .b: .sage
      case .c: .lilac
      case .d: .blushPink
      }
    }
  }

#endif
