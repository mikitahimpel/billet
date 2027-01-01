#if canImport(UIKit)
  import Design
  import SwiftUI
  import UsInterface
  import WidgetUI
  import Wire

  /// Our own card for a film or show, drawn wherever there is no poster: the title over "2016 · Drama" on the
  /// raised surface, set like a book's cover rather than a missing picture. Posters are someone else's art; the
  /// titles' free source has none (docs/titles-source.md).
  struct TitleArt: View {
    enum Scale {
      /// A search result's thumbnail: the surface alone, which the result's own title sits beside.
      case thumbnail
      /// A tile of the list's grid.
      case tile
      /// Pick tonight's card, the title card's poster, a match.
      case card
    }

    let title: String
    var caption: String?
    var scale: Scale
    var showsText = true
    /// The corner its caller clips it to, so the card's edge follows the clip.
    var radius = Radius.inner

    var body: some View {
      Color.clear
        .cardSurface(radius: radius)
        .overlay(alignment: .bottomLeading) {
          if showsText && scale != .thumbnail {
            VStack(alignment: .leading, spacing: Space.xs) {
              titleText
                .foregroundStyle(Ink.text)
                .lineLimit(titleLines)
                .minimumScaleFactor(Self.titleShrink)
              if let caption, !caption.isEmpty {
                captionText(caption)
                  .foregroundStyle(Ink.textSecondary)
                  .lineLimit(2)
              }
            }
            .padding(padding)
          }
        }
        .accessibilityHidden(true)
    }

    /// How far a long title may shrink before it wraps to a further line, so "The Princess Bride" stays whole.
    private static let titleShrink = 0.7

    /// A tile keeps room for four lines: a three-column grid leaves a long title a word or two a line.
    private var titleLines: Int {
      switch scale {
      case .thumbnail, .tile: 4
      case .card: 5
      }
    }

    private var padding: CGFloat {
      switch scale {
      case .thumbnail, .tile: Space.s
      case .card: Space.l
      }
    }

    @ViewBuilder
    private var titleText: some View {
      switch scale {
      case .thumbnail, .tile: Text(title).font(.ourioCallout.weight(.semibold))
      case .card: Text(title).font(.ourioTitle)
      }
    }

    @ViewBuilder
    private func captionText(_ caption: String) -> some View {
      switch scale {
      case .thumbnail, .tile: Text(caption).font(.ourioMicro)
      case .card: Text(caption).font(.ourioCallout)
      }
    }
  }

  #Preview("Title cards") {
    HStack(spacing: Space.m) {
      TitleArt(title: "Arrival", caption: "2016 · Drama film", scale: .tile)
        .aspectRatio(2 / 3, contentMode: .fit)
        .corners(.inner)
      TitleArt(
        title: "Severance", caption: "2022 · Drama television series", scale: .tile
      )
      .aspectRatio(2 / 3, contentMode: .fit)
      .corners(.inner)
      TitleArt(title: "Past Lives", scale: .thumbnail)
        .aspectRatio(2 / 3, contentMode: .fit)
        .corners(.inner)
    }
    .padding(Space.gutter)
  }
#endif
