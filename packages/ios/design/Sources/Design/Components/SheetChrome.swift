import SwiftUI

extension View {
  /// On a `BilletSheet`'s content: the system back chevron, leading in the bar, for a step inside the
  /// sheet that its state machine drives (a case file's page, a quiz's previous question). A page
  /// pushed with `NavigationLink` gets the same chevron from the stack without this. Close stays
  /// trailing, so a sheet with a back never confirms.
  /// - Parameters:
  ///   - destination: Where back goes, read by VoiceOver: "Back to the case file".
  ///   - action: Nil on the sheet's first step, which has no back; the content keeps its identity.
  public func sheetBack(_ destination: String? = nil, action: (() -> Void)?) -> some View {
    modifier(SheetBack(destination: destination, action: action))
  }

  /// On a `BilletSheet`'s content: a "More" menu in the bar for the sheet's rare actions (a new
  /// board, start over), so they stay out of the bottom action slot. It is its own button on the
  /// trailing side beside close, so a back keeps the leading corner alone and the title stays
  /// centred. A destructive item opens a `destructiveConfirmation`.
  /// - Parameter isVisible: False on a step with nothing to offer; the content keeps its identity.
  public func sheetMenu<Items: View>(
    isVisible: Bool = true, @ViewBuilder _ items: () -> Items
  ) -> some View {
    modifier(SheetMenu(isVisible: isVisible, items: items()))
  }

  /// Asks before something is thrown away: the system alert, with Cancel and the action in red.
  /// Confirming plays `Haptic.destructive`.
  /// - Parameter action: The verb on the red button, never "OK" or "Yes": "Start new board".
  public func destructiveConfirmation(
    _ title: String, message: String? = nil, action: String, isPresented: Binding<Bool>,
    perform: @escaping () -> Void
  ) -> some View {
    modifier(
      DestructiveConfirmation(
        title: title, message: message, action: action, isPresented: isPresented, perform: perform))
  }
}

private struct SheetBack: ViewModifier {
  let destination: String?
  let action: (() -> Void)?
  @Environment(\.haptics) private var haptics

  func body(content: Content) -> some View {
    content
      #if os(iOS)
        .navigationBarBackButtonHidden(action != nil)
      #endif
      .toolbar {
        if let action {
          ToolbarItem(placement: .navigation) {
            Button {
              haptics.play(.selection)
              action()
            } label: {
              Image(systemName: "chevron.backward")
            }
            .accessibilityLabel(destination.map { "Back to \($0)" } ?? "Back")
            .accessibilityIdentifier("sheetBack")
          }
        }
      }
  }
}

private struct SheetMenu<Items: View>: ViewModifier {
  let isVisible: Bool
  let items: Items

  private static var placement: ToolbarItemPlacement {
    #if os(iOS)
      .topBarTrailing
    #else
      .primaryAction
    #endif
  }

  func body(content: Content) -> some View {
    content.toolbar {
      if isVisible {
        ToolbarItem(placement: Self.placement) {
          Menu {
            items
          } label: {
            Image(systemName: "ellipsis")
          }
          .accessibilityLabel("More")
          .accessibilityIdentifier("sheetMenu")
        }
      }
    }
  }
}

private struct DestructiveConfirmation: ViewModifier {
  let title: String
  let message: String?
  let action: String
  @Binding var isPresented: Bool
  let perform: () -> Void
  @Environment(\.haptics) private var haptics

  func body(content: Content) -> some View {
    content.alert(title, isPresented: $isPresented) {
      Button(action, role: .destructive) {
        haptics.play(.destructive)
        perform()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      if let message { Text(message) }
    }
  }
}

#Preview("Sheet chrome") {
  @Previewable @State var asking = false
  BothSchemes {
    NavigationStack {
      Page {
        SectionHeader("By the sofa")
        Card { Text("The basket is empty.").font(.ourioBody).foregroundStyle(Ink.text) }
      }
      .navigationTitle("The fish plush is gone")
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .sheetBack("the case file") {}
      .sheetMenu {
        Button("New board", systemImage: "arrow.clockwise", role: .destructive) { asking = true }
      }
      .destructiveConfirmation(
        "Start a new board?", message: "This board goes for both of you.",
        action: "Start new board", isPresented: $asking
      ) {}
    }
  }
}
