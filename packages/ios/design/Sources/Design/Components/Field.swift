import SwiftUI

/// `.focused`, `.onSubmit`, `.submitLabel` and the input traits go on the `Field` itself.
public struct Field: View {
  let placeholder: String
  @Binding var text: String
  let axis: Axis
  let lines: ClosedRange<Int>
  let font: Font
  let failed: Bool

  public init(
    _ placeholder: String, text: Binding<String>, axis: Axis = .horizontal,
    lines: ClosedRange<Int> = 1...1, font: Font = .ourioBody, failed: Bool = false
  ) {
    self.placeholder = placeholder
    _text = text
    self.axis = axis
    self.lines = lines
    self.font = font
    self.failed = failed
  }

  public var body: some View {
    TextField(
      placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(Ink.textTertiary),
      axis: axis
    )
    .lineLimit(lines)
    .font(font)
    .foregroundStyle(Ink.text)
    .fieldSurface(failed: failed)
  }
}

/// A one-line field that adds what is typed to a list: the honey add button sits inside the
/// capsule's trailing end, concentric with it, and stays disabled while the field is blank. Return
/// adds too. `.focused`, `.submitLabel` and the input traits go on the `AddField` itself.
public struct AddField: View {
  let placeholder: String
  @Binding var text: String
  let label: String
  let add: () -> Void

  /// - Parameter label: What the add button says to VoiceOver, such as "Add milk".
  public init(
    _ placeholder: String, text: Binding<String>, label: String = "Add",
    add: @escaping () -> Void
  ) {
    self.placeholder = placeholder
    _text = text
    self.label = label
    self.add = add
  }

  private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  public var body: some View {
    HStack(spacing: Space.s) {
      TextField(
        placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(Ink.textTertiary)
      )
      .font(.ourioBody)
      .foregroundStyle(Ink.text)
      .onSubmit(add)
      RoundButton(symbol: "plus", label: label, style: .honey, action: add)
        .disabled(!canAdd)
    }
    .tint(Ink.accentText)
    .padding(.leading, Space.gutter)
    .padding(.trailing, FieldMetrics.buttonInset)
    .padding(.vertical, FieldMetrics.buttonInset)
    .frame(maxWidth: .infinity, minHeight: Size.button, alignment: .leading)
    .fieldShape(failed: false)
  }
}

enum FieldMetrics {
  /// The gap round a control inside a one-line field: the field's height less the control's, halved,
  /// so the control's circle is concentric with the capsule's end.
  static let buttonInset: CGFloat = (Size.button - Size.control) / 2
}

extension View {
  /// For an input the package can't build itself. With `failed`, put an `ErrorLine` under it.
  public func fieldSurface(failed: Bool = false) -> some View {
    self
      .tint(Ink.accentText)
      .padding(.horizontal, Space.gutter)
      .padding(.vertical, Space.m)
      .frame(maxWidth: .infinity, minHeight: Size.button, alignment: .leading)
      .fieldShape(failed: failed)
  }

  fileprivate func fieldShape(failed: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
    return
      self
      .background {
        shape.fill(Ink.surfaceRaised)
        if failed { shape.fill(Ink.destructive.opacity(0.12)) }
      }
      .overlay {
        shape.strokeBorder(
          failed ? Ink.destructive : Ink.separator, lineWidth: failed ? 1.5 : 0.5)
      }
      .containerShape(shape)
      .contentShape(shape)
  }
}

#Preview("Field") {
  BothSchemes {
    VStack(spacing: Space.m) {
      Field("A few words (optional)", text: .constant(""), axis: .vertical, lines: 1...3)
      Field("Name", text: .constant("Mikita"))
      Field("Code", text: .constant("K7QM"), failed: true)
      ErrorLine("That code isn't working.")
      AddField("Add something to buy", text: .constant("")) {}
      AddField("Add something to buy", text: .constant("Oat milk"), label: "Add Oat milk") {}
      PrimaryButton("Pair") {}
      Card {
        VStack(spacing: Space.m) {
          Field("Code", text: .constant(""))
            .multilineTextAlignment(.center)
          SecondaryButton("Pair") {}
        }
      }
    }
    .padding(Space.gutter)
  }
}
