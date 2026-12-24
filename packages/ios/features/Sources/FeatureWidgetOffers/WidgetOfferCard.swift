import Design
import SwiftUI
import WidgetOffersInterface

/// An offer on Home: its picture, what it is, a close and "Show me how". It opens nothing by itself.
public struct WidgetOfferCard<Art: View>: View {
  let copy: WidgetOfferCopy
  let art: Art
  let open: () -> Void
  let dismiss: () -> Void
  @Environment(\.haptics) private var haptics
  @ScaledMetric(relativeTo: .headline) private var artSide: CGFloat = Size.cardMark

  public init(
    copy: WidgetOfferCopy, open: @escaping () -> Void, dismiss: @escaping () -> Void,
    @ViewBuilder art: () -> Art
  ) {
    self.copy = copy
    self.open = open
    self.dismiss = dismiss
    self.art = art()
  }

  public var body: some View {
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack(alignment: .top, spacing: Space.m) {
          art
            .frame(width: artSide, height: artSide)
            .corners(.inner)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: Space.xs) {
            Text(copy.title)
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
            Text(copy.text)
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
          }
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityElement(children: .combine)
          Spacer(minLength: 0)
          closeButton
        }
        SecondaryButton(copy.action, symbol: "hand.tap.fill") {
          haptics.play(.selection)
          open()
        }
        .accessibilityIdentifier("widgetOffer.open")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("widgetOffer")
  }

  private var closeButton: some View {
    Button {
      haptics.play(.selection)
      dismiss()
    } label: {
      Image(systemName: "xmark")
        .font(.ourioCallout.weight(.semibold))
        .foregroundStyle(Ink.textSecondary)
        .frame(minWidth: Size.control, minHeight: Size.control)
        .contentShape(.rect)
    }
    .buttonStyle(PressScaleStyle())
    .accessibilityLabel("Close")
    .accessibilityIdentifier("widgetOffer.close")
  }
}
