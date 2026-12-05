#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// "One list for both" (Plus): the board starts where the two lists meet, either partner moves a
  /// card the same three ways as when ranking, and "Save" keeps it for both
  /// (docs/tier-lists.md#make-one-together-plus).
  struct TiersTogetherPage: View {
    let model: TiersModel
    let game: TierGame
    let board: TierBoard
    let partner: String
    let sending: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
        Text(TiersCopy.togetherTitle)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text(TiersCopy.togetherLine)
          .font(.ourioBody)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        if let together = game.together {
          Text(TiersCopy.lastMoved(together, partner: partner))
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
        }
        ForEach(TierRow.allCases, id: \.self) { row in
          TierLane(model: model, row: row, board: board)
        }
        if !board.unplaced.isEmpty {
          UnplacedLane(model: model, board: board)
        }
        PrimaryButton(TiersCopy.saveTogether) { model.send(.togetherSaveTapped) }
          .disabled(!board.isComplete || sending)
          .accessibilityIdentifier("tiersTogetherSave")
      }
    }
  }
#endif
