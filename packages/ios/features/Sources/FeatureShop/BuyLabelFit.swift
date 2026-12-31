#if canImport(UIKit)
  import Design
  import SwiftUI

  /// A buy button's words: one line, shrinking a little, until the accessibility sizes, where
  /// "Need 17 more" at full size is wider than any phone and wraps instead.
  struct BuyLabelFit: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
      content
        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
        .minimumScaleFactor(0.8)
        .multilineTextAlignment(.center)
    }
  }

  /// A buy button's words and price on one line, or the price under the words where the line is
  /// wider than the button, so neither is cut short.
  struct BuyLine<Price: View>: View {
    let words: Text
    @ViewBuilder let price: Price

    var body: some View {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s) {
          words
          price
        }
        VStack(spacing: Space.xs) {
          words
          price
        }
      }
    }
  }

  extension View {
    func buyLabelFit() -> some View { modifier(BuyLabelFit()) }
  }
#endif
