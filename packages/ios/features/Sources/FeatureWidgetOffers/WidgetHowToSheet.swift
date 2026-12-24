import Design
import SwiftUI
import WidgetOffersInterface

/// How to add the widget an offer points at: a live preview of it on its screen, then the system's
/// own gestures, step by step. iOS lets no app add a widget, so these steps are the whole feature.
/// "Got it" and the bar's close both end it through `close`.
public struct WidgetHowToSheet<Preview: View>: View {
  let copy: WidgetOfferCopy
  let preview: Preview
  let close: () -> Void

  public init(
    copy: WidgetOfferCopy, close: @escaping () -> Void, @ViewBuilder preview: () -> Preview
  ) {
    self.copy = copy
    self.close = close
    self.preview = preview()
  }

  public var body: some View {
    BilletSheet(copy.sheetTitle, size: .large) {
      VStack(alignment: .leading, spacing: Space.section) {
        preview
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("A preview of the widget")
        VStack(alignment: .leading, spacing: Space.l) {
          ForEach(Array(copy.steps.enumerated()), id: \.offset) { index, step in
            HowToStep(number: index + 1, text: step)
          }
        }
        Text(copy.footer)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
      }
    } primary: {
      PrimaryButton("Got it", action: close)
        .accessibilityIdentifier("widgetHowTo.done")
    }
    .accessibilityIdentifier("widgetHowTo")
  }
}

/// One gesture: its number in a tile, the words beside it.
struct HowToStep: View {
  let number: Int
  let text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      RowIcon(symbol: "\(number).circle.fill", size: Size.tileMark, style: .well)
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] }
      Text(text)
        .font(.ourioBody)
        .foregroundStyle(Ink.text)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("Step \(number). \(text)")
  }
}
