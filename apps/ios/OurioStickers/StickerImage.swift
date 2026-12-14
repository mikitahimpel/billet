import DrawInterface
import Ink
import SwiftUI
import Wire
import WidgetUI

/// One drawing as a sticker PNG: the strokes on a clear background, each with a white rim so dark ink still reads on
/// a dark chat.
enum StickerImage {
    /// Messages' largest sticker is 206 points; at 3x that is the 618 pixels it recommends, well under its 500 KB cap.
    static let side: CGFloat = 206
    static let scale: CGFloat = 3
    /// Rim around every line, as a fraction of the sticker's side.
    static let rim = 0.03
    static let margin = 0.06
    static let rimColor = "#FFFFFF"

    /// Writes the sticker for `entry` into `folder` unless it is already there, and returns its file.
    @MainActor
    static func file(for entry: StickerDrawings.Entry, in folder: URL) -> URL? {
        let url = folder.appending(path: "\(entry.noteID).png")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        guard let strokes = try? InkDecoder.decode(entry.compact), !strokes.isEmpty,
              let data = png(strokes)
        else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    @MainActor
    private static func png(_ strokes: [Stroke]) -> Data? {
        let renderer = ImageRenderer(content: Sticker(strokes: strokes).frame(width: side, height: side))
        renderer.scale = scale
        renderer.isOpaque = false
        return renderer.uiImage?.pngData()
    }

    private struct Sticker: View {
        let strokes: [Stroke]

        var body: some View {
            Canvas { context, size in
                let fitted = DrawingCard.fitted(strokes, in: size, margin: StickerImage.margin + StickerImage.rim)
                for stroke in fitted {
                    let rimmed = Stroke(
                        color: StickerImage.rimColor, width: stroke.width + 2 * StickerImage.rim,
                        points: stroke.points)
                    InkLayer.draw(rimmed, in: &context, width: size.width)
                }
                for stroke in fitted {
                    InkLayer.draw(stroke, in: &context, width: size.width)
                }
            }
        }
    }
}
