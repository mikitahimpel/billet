import Design
import SwiftUI
import WhatsNewInterface

/// A release's picture, title and items, as the sheet and Settings' page both show them.
public struct WhatsNewList<Art: View>: View {
  let release: WhatsNewRelease
  let art: Art

  public init(release: WhatsNewRelease, @ViewBuilder art: () -> Art) {
    self.release = release
    self.art = art()
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Space.section) {
      header
      VStack(alignment: .leading, spacing: Space.l) {
        ForEach(release.items) { item in
          WhatsNewItemRow(item: item)
        }
      }
    }
  }

  private var header: some View {
    VStack(spacing: Space.s) {
      art
        .scaledToFit()
        .frame(maxWidth: EmptyStateArt.size, maxHeight: EmptyStateArt.size)
        .accessibilityHidden(true)
      Text(release.title)
        .font(.ourioTitle)
        .foregroundStyle(Ink.text)
        .accessibilityAddTraits(.isHeader)
      Text(WhatsNewCopy.intro)
        .font(.ourioCallout)
        .foregroundStyle(Ink.textSecondary)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
  }
}

/// The tile beside the words, or above them at accessibility sizes, where beside them it would
/// leave the words a narrow column.
struct WhatsNewItemRow: View {
  let item: WhatsNewItem
  @Environment(\.dynamicTypeSize) private var typeSize

  private var layout: AnyLayout {
    typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
      : AnyLayout(HStackLayout(alignment: .top, spacing: Space.l))
  }

  var body: some View {
    layout {
      RowIcon(symbol: item.symbol, tint: item.tint.color, size: Size.cardMark, style: .clay)
      VStack(alignment: .leading, spacing: Space.xxs) {
        Text(item.title)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        Text(item.line)
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("whats-new-\(item.id)")
  }
}

enum WhatsNewCopy {
  static let barTitle = "What's new"
  static let intro = "A few new things for the two of you."
  static let continueTitle = "Continue"
}

extension WhatsNewTint {
  var color: Color {
    switch self {
    case .honey: .honey
    case .blush: .blushPink
    case .sage: .sage
    case .lilac: .lilac
    }
  }
}
