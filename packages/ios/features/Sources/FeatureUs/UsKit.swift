#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import SwiftUI
  import Design
  import UsInterface

  /// A line under a sheet's title. It keeps its line while `text` is nil, as bars while `loading`,
  /// so the page under it never moves when the line arrives (docs/design-system.md, rule 20).
  public struct SheetSubtitle: View {
    let text: String?
    let loading: Bool

    public init(text: String?, loading: Bool = false) {
      self.text = text
      self.loading = loading
    }

    /// Words of a usual length, drawn as bars while loading.
    private static let standIn = "Where the two of you are"

    public var body: some View {
      let empty = text == nil && !loading
      Text(text ?? Self.standIn)
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentTransition(.opacity)
        .opacity(empty ? 0 : 1)
        .loadingPlaceholder(loading && text == nil)
        .accessibilityHidden(empty)
        .animation(Motion.fade(), value: text)
    }
  }

  extension View {
    func addToolbarButton(_ label: String = "Add", action: @escaping () -> Void) -> some View {
      toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(action: action) { Image(systemName: "plus") }
            .accessibilityLabel(label)
        }
      }
    }
  }

  struct UsCheck: View {
    let done: Bool

    var body: some View {
      ZStack {
        Circle()
          .strokeBorder(done ? .clear : Ink.textSecondary, lineWidth: 1.5)
        if done {
          Circle().fill(Color.honey)
          Image(systemName: "checkmark")
            .font(.ourioMicro)
            .foregroundStyle(Ink.heroInk)
        }
      }
      .frame(width: 26, height: 26)
      .contentShape(.circle)
    }
  }

  public struct UsField: View {
    let placeholder: String
    @Binding var text: String

    public init(placeholder: String, text: Binding<String>) {
      self.placeholder = placeholder
      _text = text
    }

    public var body: some View {
      Field(placeholder, text: $text)
    }
  }

  /// A list's own "add" line: what is typed goes in as it is with Add or Return, and the field stays up for the next one.
  struct AddItemField: View {
    let placeholder: String
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var onAdd: () -> Void

    private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
        : AnyLayout(HStackLayout(alignment: .center, spacing: Space.s))
      layout {
        Field(placeholder, text: $text)
          .focused(focused)
          .submitLabel(.done)
          .onSubmit(onAdd)
        PrimaryButton(
          "Add", symbol: "plus", fullWidth: dynamicTypeSize.isAccessibilitySize, action: onAdd
        )
        .disabled(!canAdd)
        .accessibilityLabel(canAdd ? "Add \(text)" : "Add")
      }
    }
  }

  /// The first row of a list that adds through a sheet: says what tapping it adds.
  struct AddRow: View {
    let title: String
    var action: () -> Void

    var body: some View {
      Button(action: action) {
        Row(title, symbol: "plus") { EmptyView() }
      }
      .buttonStyle(RowButtonStyle())
    }
  }

  public struct UsIcon: View {
    let glyph: UsGlyph
    var size: CGFloat = 44

    public init(glyph: UsGlyph, size: CGFloat = 44) {
      self.glyph = glyph
      self.size = size
    }

    public var body: some View {
      RowIcon(symbol: glyph.symbol, tint: glyph.tint.color, size: size)
    }
  }

  struct UsGlyphPicker: View {
    @Binding var selection: UsGlyph

    private static let iconSize: CGFloat = 34
    private static let ringGap: CGFloat = 3
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Space.m), count: 8)

    var body: some View {
      LazyVGrid(columns: columns, spacing: Space.m) {
        ForEach(UsGlyph.palette, id: \.self) { glyph in
          Button {
            selection = glyph
          } label: {
            UsIcon(glyph: glyph, size: Self.iconSize)
              .opacity(selection == glyph ? 1 : 0.55)
              .scaleEffect(selection == glyph ? 1.08 : 1)
              .overlay {
                if selection == glyph { RowIcon.ring(size: Self.iconSize, gap: Self.ringGap) }
              }
          }
          .buttonStyle(PressScaleStyle())
          .animation(Motion.spring(0.2), value: selection)
        }
      }
      .padding(CardMetrics.padding)
      .cardSurface()
    }
  }

  extension EmptyState where Actions == EmptyView {
    public init(icon: UsGlyph, title: String, text: String) {
      self.init(symbol: icon.symbol, title: title, text: text, tint: icon.tint.color)
    }
  }

  extension EmptyState {
    public init(icon: UsGlyph, title: String, text: String, @ViewBuilder actions: () -> Actions) {
      self.init(
        symbol: icon.symbol, title: title, text: text, tint: icon.tint.color, actions: actions)
    }
  }
#endif
