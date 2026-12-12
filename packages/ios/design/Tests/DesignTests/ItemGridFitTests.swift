import SwiftUI
import Testing

@testable import Design

#if canImport(UIKit)
  import UIKit
#else
  import AppKit
#endif

/// A card wider than its column is drawn over its neighbour, so every card of a two-column grid
/// must measure at most one column, whatever its footer holds.
@MainActor
@Suite struct ItemGridFitTests {
  /// An iPhone SE and a Pro Max, less the sheet's gutters.
  nonisolated static let screens: [CGFloat] = [375, 440]
  nonisolated static let typeSizes: [DynamicTypeSize] = [.large, .xxxLarge]

  @Test(arguments: screens, typeSizes)
  func twoCardsSideBySideNeverOverlap(screen: CGFloat, typeSize: DynamicTypeSize) {
    let grid = EqualGridLayout(columns: 2, spacing: Space.m)
    let width = screen - 2 * Space.gutter
    let column = grid.columnWidth(width)
    let card = measured(Self.crowdedCard.dynamicTypeSize(typeSize), width: column)
    let secondStart = column + Space.m
    #expect(card.width <= column)
    #expect(card.width <= secondStart)
    #expect(secondStart + card.width <= width)
  }

  /// A long name and line, a badge, and a footer of three colour swatches with 44 pt hit areas:
  /// wider in a row than an SE's column.
  private static var crowdedCard: some View {
    let open: () -> Void = {}
    return ItemCard(
      "Floor cushion, terracotta", subtitle: "Sinks just right for two, and Tofu takes the middle.",
      open: open, selected: true
    ) {
      Ink.well
    } leadingBadge: {
      Chip("Plus", symbol: "sparkles", style: .honey)
    } trailingBadge: {
      EmptyView()
    } footer: {
      FlowRow(spacing: Space.xs) {
        ForEach(0..<3, id: \.self) { _ in
          Circle()
            .frame(width: Size.tileMark, height: Size.tileMark)
            .frame(minWidth: Size.control, minHeight: Size.control)
        }
      }
    }
  }

  private func measured(_ view: some View, width: CGFloat) -> CGSize {
    let proposal = CGSize(width: width, height: .greatestFiniteMagnitude)
    #if canImport(UIKit)
      return UIHostingController(rootView: view).sizeThatFits(in: proposal)
    #else
      return NSHostingController(rootView: view).sizeThatFits(in: proposal)
    #endif
  }
}
