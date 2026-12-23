import SwiftUI
import UIKit

/// The room's view as the screen shows it: a snapshot of the screen to stand in for the room, a picture of the room
/// to keep for the next launch, and a few samples that tell a drawn room from an empty one.
///
/// The samples and the kept picture are pixels read back with `drawHierarchy`. A `RealityView` that has once shrunk
/// to a point (`RoomViewSize`) reads back as empty from then on, though the screen shows it; so an empty read means
/// "not known", never "not drawn" (docs/scene-loading.md).
@MainActor
final class RoomPixels {
    /// The view the room draws into is found from this probe beside it.
    private weak var probe: UIView?

    /// Samples across the room's view, for telling a drawn room from an empty one.
    private static let sampleSize = CGSize(width: 12, height: 26)
    /// A drawn room covers about two thirds of its view; an empty one nothing but the heart bubble's few pixels.
    private static let drawnShare = 0.3
    /// The room draws at two pixels a point at most (`RoomRendering.scale`): a sharper picture would only weigh more.
    private static let pictureScale: CGFloat = 2
    /// How many hosts up from the probe the room's view is looked for.
    private static let searchDepth = 6
    /// Opaque enough to count as drawn.
    private static let opaqueAlpha: UInt8 = 128

    func attach(_ probe: UIView) { self.probe = probe }

    /// The system's copy of the screen as it shows the room now, or nil while the room is not in a window. The whole
    /// window, not the room's view: a `RealityView` that has once shrunk to a point snapshots as empty on its own,
    /// though the window's copy holds it. The shell's bars over it are drawn again live, on top. Not while something
    /// is presented over the room (a hint's popover, say): the copy would bring it back with the room.
    func snapshot() -> UIView? {
        guard let window = probe?.window, window.rootViewController?.presentedViewController == nil else { return nil }
        return window.snapshotView(afterScreenUpdates: false)
    }

    /// The room's view as pixels, or nil while they can't be read or show no room.
    func picture() -> UIImage? {
        guard let view = roomView, view.window != nil else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(view.traitCollection.displayScale, Self.pictureScale)
        format.opaque = false
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
        guard let small = Self.shrink(image), let alphas = Self.alphas(of: small) else { return nil }
        return Self.share(alphas) >= Self.drawnShare ? image : nil
    }

    /// True when the room's pixels can be read and show a room. False says nothing (see the type's note).
    func showsRoom() -> Bool {
        guard let view = roomView, view.window != nil else { return false }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: Self.sampleSize, format: format).image { _ in
            view.drawHierarchy(in: CGRect(origin: .zero, size: Self.sampleSize), afterScreenUpdates: false)
        }
        guard let alphas = Self.alphas(of: image) else { return false }
        return Self.share(alphas) >= Self.drawnShare
    }

    /// The largest Metal view near the probe: the room's `RealityView`, or its own frame loop's view. The nearest
    /// host that holds one wins, so a game's corner further up is never taken for the room.
    private var roomView: UIView? {
        var ancestor = probe?.superview
        for _ in 0..<Self.searchDepth {
            guard let current = ancestor else { return nil }
            if let found = Self.largestMetalView(in: current) { return found }
            ancestor = current.superview
        }
        return nil
    }

    private static func largestMetalView(in view: UIView) -> UIView? {
        var best: UIView?
        var stack = [view]
        while let next = stack.popLast() {
            if next.layer is CAMetalLayer, next.bounds.width > 1, area(next) > best.map(area) ?? 0 { best = next }
            stack.append(contentsOf: next.subviews)
        }
        return best
    }

    private static func area(_ view: UIView) -> CGFloat { view.bounds.width * view.bounds.height }

    private static func shrink(_ image: UIImage) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: sampleSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: sampleSize))
        }
    }

    private static func share(_ alphas: [UInt8]) -> Double {
        Double(alphas.filter { $0 >= opaqueAlpha }.count) / Double(max(alphas.count, 1))
    }

    private static func alphas(of image: UIImage) -> [UInt8]? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        // RGBA: every fourth byte, from the fourth, is a pixel's alpha.
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }
}

/// An empty view beside the room's, through which `RoomPixels` finds the view the room draws into.
struct RoomPixelsProbe: UIViewRepresentable {
    let pixels: RoomPixels

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isHidden = true
        pixels.attach(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { pixels.attach(view) }
}
