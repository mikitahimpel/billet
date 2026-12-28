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

/// Content that is still loading and has no words of its own yet, drawn in `loadingPlaceholder()` at
/// the size of what it becomes: rows where a section of rows will be, lines where a paragraph will
/// be, a block where a card or a picture will be. A view that has its frame already (a card with
/// last launch's words) takes `.loadingPlaceholder()` instead.
public struct Placeholder: View {
  public enum Shape: Equatable, Sendable {
    /// A `GroupedSection` of `Row`s with an icon, a title and a detail line.
    case rows(Int, header: String? = nil)
    /// A paragraph of body text this many lines tall.
    case lines(Int)
    /// A card or a picture this many times as wide as it is tall, as wide as it may be.
    case block(aspect: CGFloat)
  }

  let shape: Shape

  public init(_ shape: Shape) { self.shape = shape }

  public var body: some View {
    content.loadingPlaceholder()
  }

  @ViewBuilder private var content: some View {
    switch shape {
    case .rows(let count, let header):
      GroupedSection(header: header) {
        ForEach(0..<count, id: \.self) { _ in
          Row("Something to show", detail: "A line about it", symbol: "circle.fill")
        }
      }
    case .lines(let count):
      Text(Self.paragraph)
        .font(.ourioBody)
        .foregroundStyle(Ink.textSecondary)
        .lineLimit(count, reservesSpace: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    case .block(let aspect):
      Color.clear
        .aspectRatio(aspect, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .wellSurface(.card)
    }
  }

  /// Long enough to fill any number of lines a placeholder asks for; the bars are all that shows.
  private static let paragraph = String(
    repeating: "Words that are still on their way here. ", count: 12)
}

#Preview("Loading placeholder") {
  BothSchemes {
    VStack(alignment: .leading, spacing: Space.l) {
      Text("Couple quiz").font(.ourioHeadline).foregroundStyle(Ink.text)
      Text("Waiting for your partner's answers.").font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .loadingPlaceholder()
      Chip("See my answers").loadingPlaceholder()
      Placeholder(.lines(3))
      Placeholder(.rows(2, header: "Recently"))
      Placeholder(.block(aspect: 3))
    }
    .padding(Space.gutter)
  }
}
