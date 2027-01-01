import SwiftUI

/// A point on a short scale, such as 1 to 5: equal buttons in one row on a card, the end words
/// under the first and the last. VoiceOver reads it as one adjustable control: swipe up or down to move.
public struct ScalePicker: View {
  let label: String
  let points: Int
  let low: String
  let high: String
  let value: Int?
  let choose: (Int) -> Void

  public init(
    _ label: String, points: Int, low: String, high: String, value: Int?,
    choose: @escaping (Int) -> Void
  ) {
    self.label = label
    self.points = max(points, 2)
    self.low = low
    self.high = high
    self.value = value
    self.choose = choose
  }

  public var body: some View {
    VStack(spacing: Space.s) {
      HStack(spacing: Space.s) {
        ForEach(1...points, id: \.self) { point in
          Button {
            choose(point)
          } label: {
            face(point)
          }
          .buttonStyle(PressScaleStyle())
        }
      }
      // On one card like a list of choices, so the points' corners sit concentric inside its own.
      .padding(CardMetrics.padding)
      .cardSurface()
      HStack(alignment: .top) {
        Text(low)
          .multilineTextAlignment(.leading)
        Spacer(minLength: Space.m)
        Text(high)
          .multilineTextAlignment(.trailing)
      }
      .font(.ourioCaption)
      .foregroundStyle(Ink.textSecondary)
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(spokenValue)
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: choose(min((value ?? 0) + 1, points))
      case .decrement: choose(max((value ?? 2) - 1, 1))
      @unknown default: break
      }
    }
    .sensoryFeedback(.selection, trigger: value)
  }

  private func face(_ point: Int) -> some View {
    let chosen = value == point
    return Text("\(point)")
      .font(.ourioHeadline.monospacedDigit())
      .foregroundStyle(chosen ? Ink.heroInk : Ink.text)
      .frame(maxWidth: .infinity, minHeight: Size.button)
      .background(
        chosen ? AnyShapeStyle(Ink.accentFace) : AnyShapeStyle(Ink.surfaceRaised),
        in: .rect(cornerRadius: Radius.inner, style: .continuous)
      )
      .contentShape(.rect)
  }

  private var spokenValue: String {
    guard let value else { return "None chosen, \(low) to \(high)" }
    if value == 1 { return "1 of \(points), \(low)" }
    if value == points { return "\(points) of \(points), \(high)" }
    return "\(value) of \(points)"
  }
}

#Preview("Scale picker") {
  @Previewable @State var value: Int? = 2
  BothSchemes {
    ScalePicker(
      "How much do you like a quiet night in?", points: 5, low: "Not much", high: "Very much",
      value: value
    ) { value = $0 }
    .padding(Space.gutter)
  }
}
