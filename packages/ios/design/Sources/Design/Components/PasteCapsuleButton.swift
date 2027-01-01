import CoreTransferable
import SwiftUI

/// The system Paste button in the app's capsule: it pastes without the "Allow Paste" prompt and greys
/// out with nothing to paste. `titled` is `Size.button` tall and fills its width, so it pairs with a
/// `SecondaryButton`; `iconOnly` sits beside a field. iOS draws its fill and label, so only the
/// tint, shape and size are ours.
public struct PasteCapsuleButton<Payload: Transferable>: View {
  public enum Look: Sendable {
    case titled
    case iconOnly
  }

  let look: Look
  let paste: @Sendable ([Payload]) -> Void
  @Environment(\.drawsSystemControls) private var drawsSystemControls

  public init(
    _ payload: Payload.Type, look: Look = .titled,
    paste: @escaping @Sendable ([Payload]) -> Void
  ) {
    self.look = look
    self.paste = paste
  }

  public var body: some View {
    if drawsSystemControls {
      system
    } else {
      standIn
    }
  }

  @ViewBuilder private var system: some View {
    switch look {
    case .titled:
      PasteButton(payloadType: Payload.self, onPaste: paste)
        .labelStyle(.titleAndIcon)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(.honey)
        .frame(maxWidth: .infinity, minHeight: Size.button)
    case .iconOnly:
      PasteButton(payloadType: Payload.self, onPaste: paste)
        .labelStyle(.iconOnly)
        .buttonBorderShape(.capsule)
        .tint(.honey)
    }
  }

  /// What a still drawing shows: the greyed capsule of nothing to paste, at the system button's size.
  @ViewBuilder private var standIn: some View {
    let label = Label("Paste", systemImage: "doc.on.clipboard")
      .font(.ourioHeadline)
      .foregroundStyle(Ink.disabledText)
    switch look {
    case .titled:
      label
        .labelStyle(.titleAndIcon)
        .frame(maxWidth: .infinity, minHeight: Size.button)
        .background(Ink.disabledFill, in: .capsule)
    case .iconOnly:
      label
        .labelStyle(.iconOnly)
        .frame(width: Size.control, height: Size.control)
        .background(Ink.disabledFill, in: .capsule)
    }
  }
}

extension EnvironmentValues {
  /// Controls the system draws in its own process, such as `PasteButton`, whose look depends on the
  /// pasteboard and lands a moment later. Off for a still drawing (the gallery), which shows a
  /// stand-in of their greyed state, so the same screen draws the same on any machine.
  @Entry public var drawsSystemControls = true
}
