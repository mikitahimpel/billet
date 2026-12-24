import ImageIO
import RoomInterface
import UIKit
import UniformTypeIdentifiers

/// The Living room as it last drew whole, kept on disk for the next launch to show at once. One per coat: a picture
/// of her in another coat would show the wrong cat until the room drew. Only the Living room is kept, as every launch
/// opens on it. A missing or unreadable file is no picture, and the launch shows the splash.
struct RoomKeptPicture: Sendable {
    let directory: URL

    static let live = RoomKeptPicture(
        directory: URL.cachesDirectory.appending(path: "room-pictures", directoryHint: .isDirectory))

    func url(for coat: CatCoat) -> URL {
        directory.appending(path: "home-\(coat.rawValue).png")
    }

    /// Decoded when first drawn, not here: reading the file is all a launch pays before its first frame.
    func load(for coat: CatCoat) -> UIImage? {
        UIImage(contentsOfFile: url(for: coat).path(percentEncoded: false))
    }

    /// Writes the picture away from the main thread; a failed write keeps the one before it.
    func save(_ image: CGImage, for coat: CatCoat) async {
        let target = url(for: coat)
        let directory = directory
        await Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let partial = target.appendingPathExtension("partial")
            guard let destination = CGImageDestinationCreateWithURL(
                partial as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { return }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { return }
            _ = try? FileManager.default.replaceItemAt(target, withItemAt: partial)
        }.value
    }
}
