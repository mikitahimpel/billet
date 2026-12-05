#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Ranking: the board, the count placed, and "Done" once every card has a row
  /// (docs/tier-lists.md#rank).
  struct TiersRankPage: View {
    let model: TiersModel
    let game: TierGame
    let board: TierBoard
    let droppable: Bool
    let sending: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack {
          PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
          Spacer()
          Text(TiersCopy.placed(board.placedCount, of: board.cards.count))
            .font(.ourioCaption)
            .monospacedDigit()
            .foregroundStyle(Ink.textSecondary)
        }
        Text("\(game.theme.emoji) \(game.theme.title)")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
        TiersBoard(model: model, board: board)
        PrimaryButton(sending ? "Saving your list" : "Done") { model.send(.rankingDone) }
          .disabled(!board.isComplete || sending)
          .accessibilityIdentifier("tiersRankDone")
        if droppable {
          SecondaryButton(TiersCopy.dropGame) { model.send(.dropTapped) }
        }
      }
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
