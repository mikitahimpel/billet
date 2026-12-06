import SwiftUI

extension View {
  /// The one loading style (docs/design-system.md, rule 20): the view keeps its place and its size,
  /// its words drawn as soft bars, until its data arrives. Never a spinner that changes the height.
  /// VoiceOver reads "Loading" instead of the stand-in words, and the view takes no taps meanwhile.
  public func loadingPlaceholder(_ isLoading: Bool = true) -> some View {
    modifier(LoadingPlaceholder(isLoading: isLoading))
  }
}

private struct LoadingPlaceholder: ViewModifier {
  let isLoading: Bool

  func body(content: Content) -> some View {
    if isLoading {
      content
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    } else {
      content
    }
  }
}

#Preview("Loading placeholder") {
  BothSchemes {
    VStack(alignment: .leading, spacing: Space.s) {
      Text("Couple quiz").font(.ourioHeadline).foregroundStyle(Ink.text)
      Text("Waiting for your partner's answers.").font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .loadingPlaceholder()
      Chip("See my answers").loadingPlaceholder()
    }
    .padding(Space.gutter)
  }
}
