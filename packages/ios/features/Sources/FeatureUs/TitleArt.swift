#if canImport(UIKit)
  import Design
  import SwiftUI
  import UsInterface
  import WidgetUI
  import Wire

  /// Our own card for a film or show, drawn wherever there is no poster: one flat tint picked from the title, so
  /// both phones show the same one every time, the kind's glyph, and the title over "2016 · Drama" in print ink.
  /// Posters are someone else's art; the titles' free source has none (docs/titles-source.md).
  struct TitleArt: View {
    enum Scale {
      /// A search result's thumbnail: the tint and the glyph only.
      case thumbnail
      /// A tile of the list's grid.
      case tile
      /// Pick tonight's card, the title card's poster, a match.
      case card
    }

    let title: String
    var caption: String?
    var kind: ListMediaKind?
    var scale: Scale
    var showsText = true
    @Environment(\.dynamicTypeSize) private var typeSize

    /// A tile's glyph stands over its title's first line at the accessibility sizes, so it gives way there.
    private var showsGlyph: Bool {
      guard showsText || scale == .thumbnail else { return false }
      return !(scale == .tile && typeSize.isAccessibilitySize)
    }

    var body: some View {
      Self.tint(for: title).color
        .overlay(alignment: .topTrailing) {
          // A backdrop behind other words draws the tint alone.
          if showsGlyph {
            glyph
              .foregroundStyle(Ink.heroInk.opacity(0.55))
              .padding(padding)
          }
        }
        .overlay(alignment: .bottomLeading) {
          if showsText && scale != .thumbnail {
            VStack(alignment: .leading, spacing: Space.xs) {
              titleText
                .foregroundStyle(Ink.heroInk)
                .lineLimit(scale == .card ? 4 : 3)
                .minimumScaleFactor(0.8)
              if let caption, !caption.isEmpty {
                captionText(caption)
                  .foregroundStyle(Ink.heroInk.opacity(0.75))
                  .lineLimit(2)
              }
            }
            .padding(padding)
          }
        }
        .accessibilityHidden(true)
    }

    /// Blush is kept for love and hearts, so a title never takes it.
    static let tints: [UsTint] = [.honey, .sky, .sage, .lilac, .sun, .coral]

    /// The same tint for the same title on every phone and every launch: a sum of its characters, not `hashValue`,
    /// which Swift seeds per process.
    static func tint(for title: String) -> UsTint {
      let sum = title.unicodeScalars.reduce(UInt32(0)) { $0 &+ $1.value }
      return tints[Int(sum % UInt32(tints.count))]
    }

    private var symbol: String {
      switch kind {
      case .tv: "tv"
      case .movie, nil: "film"
      }
    }

    private var padding: CGFloat {
      switch scale {
      case .thumbnail, .tile: Space.s
      case .card: Space.l
      }
    }

    @ViewBuilder
    private var glyph: some View {
      switch scale {
      case .thumbnail, .tile: Image(systemName: symbol).font(.ourioCaption)
      case .card: Image(systemName: symbol).font(.ourioHeadline)
      }
    }

    @ViewBuilder
    private var titleText: some View {
      switch scale {
      case .thumbnail, .tile: Text(title).font(.ourioCaption.weight(.semibold))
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
      TitleArt(title: "Arrival", caption: "2016 · Drama film", kind: .movie, scale: .tile)
        .aspectRatio(2 / 3, contentMode: .fit)
        .corners(.inner)
      TitleArt(
        title: "Severance", caption: "2022 · Drama television series", kind: .tv, scale: .tile
      )
      .aspectRatio(2 / 3, contentMode: .fit)
      .corners(.inner)
      TitleArt(title: "Past Lives", kind: .movie, scale: .thumbnail)
        .aspectRatio(2 / 3, contentMode: .fit)
        .corners(.inner)
    }
    .padding(Space.gutter)
  }
#endif
