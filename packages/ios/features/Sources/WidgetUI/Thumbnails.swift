#if canImport(UIKit)
  import MomentsInterface
  import UIKit

  /// Item tiles are 1024 px WebP with generous transparent margins: each place decodes them at the size it draws,
  /// and the hero fan also fades their shadows' cut edges and crops them to the artwork before aligning the pieces on the card's
  /// bottom edge.
  @MainActor
  public enum Thumbnails {
    /// A tile in a two-column grid is under 170 pt wide, 512 px at 3x.
    public static let gridTilePixels = 512
    /// A grid drops to one column at accessibility text sizes; a full-width tile at 3x.
    public static let wideTilePixels = 1024

    /// NSCache is safe from any thread; `prefetch` fills it off the main one.
    /// Bounded by decoded bytes: a 512 px tile is about 1 MB, so this holds some twenty of them and the rest are
    /// decoded again when drawn.
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
      let cache = NSCache<NSString, UIImage>()
      cache.totalCostLimit = 24 << 20
      return cache
    }()

    private nonisolated static func store(_ image: UIImage, _ key: NSString) {
      let pixels = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
      cache.setObject(image, forKey: key, cost: pixels)
    }

    public static func image(_ name: String, maxPixels: Int) -> UIImage? {
      if let cached = cache.object(forKey: key(name, maxPixels)) { return cached }
      guard let image = decode(name, maxPixels: maxPixels) else { return nil }
      store(image, key(name, maxPixels))
      return image
    }

    /// What `image` returns, only when it is decoded already; never decodes on the caller's thread.
    public static func cached(_ name: String, maxPixels: Int) -> UIImage? {
      cache.object(forKey: key(name, maxPixels))
    }

    /// Decodes `names` at `maxPixels` away from the main thread, so the views that draw them later find them ready
    /// instead of decoding each in the middle of a scroll.
    public nonisolated static func prefetch(_ names: [String], maxPixels: Int) async {
      await Task.detached(priority: .userInitiated) {
        for name in names where cache.object(forKey: key(name, maxPixels)) == nil {
          if Task.isCancelled { return }
          if let image = decode(name, maxPixels: maxPixels) { store(image, key(name, maxPixels)) }
        }
      }.value
    }

    private nonisolated static func key(_ name: String, _ maxPixels: Int) -> NSString {
      "\(name)@\(maxPixels)" as NSString
    }

    private nonisolated static func decode(_ name: String, maxPixels: Int) -> UIImage? {
      guard let url = Bundle.main.url(forResource: name, withExtension: "webp") else { return nil }
      return Downsample.image(at: url, maxPixels: maxPixels)
    }

    /// Fan pieces are at most 88 pt, so the 512 px card decode leaves enough after the crop.
    public static func trimmed(_ name: String) -> UIImage? {
      if let cached = cache.object(forKey: trimmedKey(name)) { return cached }
      guard let image = Self.image(name, maxPixels: 512) else { return nil }
      return trim(image, name)
    }

    /// `trimmed` for each of `names`, away from the main thread.
    public nonisolated static func prefetchTrimmed(_ names: [String]) async {
      await prefetch(names, maxPixels: 512)
      await Task.detached(priority: .userInitiated) {
        for name in names where cache.object(forKey: trimmedKey(name)) == nil {
          if Task.isCancelled { return }
          if let image = cache.object(forKey: key(name, 512)) { trim(image, name) }
        }
      }.value
    }

    private nonisolated static func trimmedKey(_ name: String) -> NSString {
      "\(name)/trimmed" as NSString
    }

    @discardableResult
    private nonisolated static func trim(_ image: UIImage, _ name: String) -> UIImage {
      let clean = image.fadingShadowEdges() ?? image
      let cropped = clean.trimmingTransparentEdges() ?? clean
      // The crop cuts the shadow's faint tail along the artwork's box, which reads as a rectangle on a dark card.
      let result = cropped.fadingShadowEdges() ?? cropped
      store(result, trimmedKey(name))
      return result
    }
  }

  extension UIImage {
    /// The renders carry a noisy contact shadow from a ground plane that runs off the square, so on a coloured card
    /// its cut edges read as a box. Shadow pixels (alpha below `solid`) fade to nothing over the outer `band` of the
    /// square and the faintest grain goes; the piece itself, opaque, is left as it is.
    fileprivate nonisolated func fadingShadowEdges() -> UIImage? {
      guard let cgImage else { return nil }
      let width = cgImage.width
      let height = cgImage.height
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
          data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
        let data = context.data
      else { return nil }
      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
      let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
      let solid: UInt8 = 200
      let grain: UInt8 = 14
      let band = Double(min(width, height)) * 0.18
      for y in 0..<height {
        let edgeY = Double(min(y, height - 1 - y))
        for x in 0..<width {
          let i = (y * width + x) * 4
          let alpha = pixels[i + 3]
          guard alpha < solid else { continue }
          let edge = min(1, min(Double(min(x, width - 1 - x)), edgeY) / band)
          let keep = alpha < grain ? 0 : edge * edge * (3 - 2 * edge)
          guard keep < 1 else { continue }
          // Premultiplied, so colour and alpha scale together.
          for c in 0..<4 { pixels[i + c] = UInt8(Double(pixels[i + c]) * keep) }
        }
      }
      guard let faded = context.makeImage() else { return nil }
      return UIImage(cgImage: faded, scale: scale, orientation: .up)
    }

    fileprivate nonisolated func trimmingTransparentEdges() -> UIImage? {
      guard let cgImage, cgImage.bitsPerPixel == 32,
        let data = cgImage.dataProvider?.data,
        let bytes = CFDataGetBytePtr(data)
      else { return nil }

      let alpha = cgImage.alphaInfo
      guard
        alpha == .premultipliedLast || alpha == .last || alpha == .premultipliedFirst
          || alpha == .first
      else { return nil }

      // ImageIO thumbnails usually come back BGRA (alpha first, little endian), which puts alpha in the last byte.
      let alphaFirst = alpha == .premultipliedFirst || alpha == .first
      let alphaOffset = alphaFirst != (cgImage.byteOrderInfo == .order32Little) ? 0 : 3
      let width = cgImage.width
      let height = cgImage.height
      let row = cgImage.bytesPerRow
      var minX = width
      var minY = height
      var maxX = -1
      var maxY = -1

      for y in stride(from: 0, to: height, by: 2) {
        let line = y * row
        for x in stride(from: 0, to: width, by: 2) where bytes[line + x * 4 + alphaOffset] > 12 {
          minX = min(minX, x)
          maxX = max(maxX, x)
          minY = min(minY, y)
          maxY = max(maxY, y)
        }
      }

      guard maxX >= minX, maxY >= minY else { return nil }
      let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
      guard let cropped = cgImage.cropping(to: rect) else { return nil }
      return UIImage(cgImage: cropped, scale: scale, orientation: .up)
    }
  }
#endif
