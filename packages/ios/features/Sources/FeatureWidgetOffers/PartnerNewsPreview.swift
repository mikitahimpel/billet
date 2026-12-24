import Design
import DrawInterface
import SwiftUI
import WidgetUI
import Wire

/// What the partner sent, as the Lock Screen widget would show it.
public enum PartnerNewsContent: Equatable, Sendable {
  case drawing(LatestDrawing)
  case note(text: String)
}

/// The partner's real drawing or note in the Lock Screen's rectangle, under the clock: what the
/// how-to's steps put there.
public struct PartnerNewsLockPreview: View {
  let content: PartnerNewsContent
  /// The Drawing widget's own margin in the rectangle (`DrawingWidget`).
  static let drawingMargin = 0.04

  public init(content: PartnerNewsContent) {
    self.content = content
  }

  public var body: some View {
    LockScreenStage {
      switch content {
      case .drawing(let drawing):
        let strokes = Self.white(drawing.strokes)
        Canvas { context, size in
          for stroke in DrawingCard.fitted(strokes, in: size, margin: Self.drawingMargin) {
            InkLayer.draw(stroke, in: &context, width: size.width)
          }
        }
      case .note(let text):
        Text(text)
          .font(.ourioCaption)
          .lineLimit(3)
          .multilineTextAlignment(.leading)
          .padding(Space.s)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      }
    }
  }

  /// The Lock Screen draws a widget in one vibrant white, whatever its ink.
  static func white(_ strokes: [Stroke]) -> [Stroke] {
    strokes.map { Stroke(color: "#FFFFFF", width: $0.width, points: $0.points) }
  }
}

/// The partner's drawing on its own paper, or the note's mark, small: the card's picture.
public struct PartnerNewsThumbnail: View {
  let content: PartnerNewsContent

  public init(content: PartnerNewsContent) {
    self.content = content
  }

  public var body: some View {
    switch content {
    case .drawing(let drawing):
      DrawingCard(strokes: drawing.strokes, wallpaper: LockWallpaper(paper: drawing.paper))
    case .note:
      RowIcon(symbol: "note.text", size: Size.cardMark, style: .clay)
    }
  }
}
