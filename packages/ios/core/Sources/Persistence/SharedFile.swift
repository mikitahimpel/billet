import Foundation

/// JSON files in the app group, written atomically because the app and the widget extension share them. Writes are
/// coalesced onto a background queue; call `flush()` before anything outside this process reads the files (intents
/// before they return, the app before it reloads the widgets).
public enum SharedFile {
  public static let delay: DispatchTimeInterval = .milliseconds(400)

  private static let queue = DispatchQueue(label: "com.ourio.app.shared-file", qos: .utility)
  /// Latest unwritten value per file path. Only touched on `queue`.
  nonisolated(unsafe) private static var pending:
    [String: (id: UUID, write: @Sendable () -> Void)] = [:]

  public static func url(_ path: String) -> URL { AppGroup.container.appending(path: path) }

  /// `path` inside the app group; see `read(_:at:decoder:)`.
  public static func read<Value: Decodable>(
    _ type: Value.Type, from path: String, decoder: JSONDecoder = JSONDecoder()
  ) -> Value? {
    read(type, at: url(path), decoder: decoder)
  }

  /// Sees this process's own pending write to `file` too. A file that is there but won't decode (cut short, or
  /// written in a shape this build doesn't know) moves to `<file>.unreadable` first, so the store's next save of its
  /// defaults doesn't overwrite what it held.
  public static func read<Value: Decodable>(
    _ type: Value.Type, at file: URL, decoder: JSONDecoder = JSONDecoder()
  ) -> Value? {
    queue.sync { writePending(file.path()) }
    guard let data = try? Data(contentsOf: file) else { return nil }
    if let value = try? decoder.decode(type, from: data) { return value }
    let aside = file.appendingPathExtension("unreadable")
    try? FileManager.default.removeItem(at: aside)
    try? FileManager.default.moveItem(at: file, to: aside)
    return nil
  }

  /// `path` inside the app group; see `write(_:to:)`.
  public static func write(_ value: some Encodable & Sendable, to path: String) {
    write(value, to: url(path))
  }

  public static func write(_ value: some Encodable & Sendable, to file: URL) {
    let id = UUID()
    let key = file.path()
    queue.async {
      pending[key] = (id, { store(value, at: file) })
      queue.asyncAfter(deadline: .now() + delay) {
        if pending[key]?.id == id { writePending(key) }
      }
    }
  }

  public static func flush() {
    queue.sync {
      for key in Array(pending.keys) { writePending(key) }
    }
  }

  private static func writePending(_ key: String) {
    guard let job = pending.removeValue(forKey: key) else { return }
    job.write()
  }

  private static func store(_ value: some Encodable, at target: URL) {
    try? FileManager.default.createDirectory(
      at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(value).write(to: target, options: .atomic)
  }
}
