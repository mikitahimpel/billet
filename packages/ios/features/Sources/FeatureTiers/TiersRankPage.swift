#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Ranking: the board alone; the bar names the theme and the count placed, and "Done" waits in
  /// the sheet's action slot (docs/tier-lists.md#rank).
  struct TiersRankPage: View {
    let model: TiersModel
    let board: TierBoard

    var body: some View {
      TiersBoard(model: model, board: board)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s)
        // The whole board stays on one screen; past this size the words would push the lanes off it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onAppear { model.restoreDraft() }
    }
  }

  /// The row tints, top first: the design package's warm colours in a fixed order, no violet or pink.
  enum TierTint {
    static func color(_ row: TierRow) -> Color {
      switch row {
      case .s: .honey
      case .a: .honeyBright
      case .b: .sage
      case .c: .terracotta
      case .d: .sand
      }
    }
  }

#endif
