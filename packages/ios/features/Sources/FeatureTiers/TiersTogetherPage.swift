#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// "One list for both" (Plus): the board starts where the two lists meet, either partner moves a
  /// card the same three ways as when ranking, and "Save", in the sheet's action slot, keeps it
  /// for both (docs/tier-lists.md#make-one-together-plus).
  struct TiersTogetherPage: View {
    let model: TiersModel
    let game: TierGame
    let board: TierBoard
    let partner: String

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        VStack(alignment: .leading, spacing: Space.xxs) {
          Text(TiersCopy.togetherTitle)
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
          Text(caption)
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        TiersBoard(model: model, board: board)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.m)
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var caption: String {
      guard let together = game.together else { return TiersCopy.togetherLine }
      return TiersCopy.lastMoved(together, partner: partner)
    }
  }
#endif
