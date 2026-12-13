import SwiftUI

/// Put it under a `Field(failed: true)`.
public struct ErrorLine: View {
  let text: String

  public init(_ text: String) { self.text = text }

  public var body: some View {
    Label {
      // Wraps rather than cut off when a keyboard leaves its form little height: the reason is the point.
      Text(text).font(.ourioCallout).fixedSize(horizontal: false, vertical: true)
    } icon: {
      Image(systemName: "exclamationmark.circle.fill")
    }
    .foregroundStyle(Ink.destructive)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Honey text on nothing, a control's height tall: the way out next to a primary.
public struct QuietButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.ourioHeadline)
      .foregroundStyle(isEnabled ? Ink.accentText : Ink.disabledText)
      .frame(maxWidth: .infinity, minHeight: Size.control)
      .contentShape(.rect)
      .opacity(configuration.isPressed ? 0.6 : 1)
  }
}
