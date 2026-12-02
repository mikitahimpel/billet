import Foundation
import Persistence
import Wire

/// The kinds of notifications that arrived (seen by the notification extension) and that were
/// opened, waiting for the app to count them as `PushReceived` and `PushOpened`. The kind is the
/// push's thread (`notes`, `reactions`, `streak`…), which every push the server sends names.
public enum PushKinds {
  public static let receivedPath = "Push/received-kinds.json"
  public static let openedPath = "Push/opened-kinds.json"
  /// A phone that stays away from the app for long keeps the newest only.
  public static let capacity = 50

  public static func kind(thread: String) -> String {
    ClientEvent.detail(from: thread) ?? "other"
  }

  public static func received(thread: String) { append(kind(thread: thread), to: receivedPath) }

  public static func opened(thread: String) { append(kind(thread: thread), to: openedPath) }

  /// What is waiting, emptied.
  public static func take() -> (received: [String], opened: [String]) {
    (take(receivedPath), take(openedPath))
  }

  private static func append(_ kind: String, to path: String) {
    let kinds = (SharedFile.read([String].self, from: path) ?? []) + [kind]
    SharedFile.write(Array(kinds.suffix(capacity)), to: path)
    SharedFile.flush()
  }

  private static func take(_ path: String) -> [String] {
    let kinds = SharedFile.read([String].self, from: path) ?? []
    if !kinds.isEmpty { SharedFile.write([String](), to: path) }
    return kinds
  }
}
