import Foundation
import Persistence
import ProfileInterface

extension CoupleStore {
  private static let file = "Couple/couple.json"

  /// The couple as last saved, for a reader without a store such as the notification extension.
  public nonisolated static func saved() -> Couple? { SharedFile.read(Couple.self, from: file) }

  /// The file in `directory`: the App Group the app, the widgets and the intents share.
  public convenience init(directory: URL) {
    let file = directory.appending(path: Self.file)
    self.init(
      load: { SharedFile.read(Couple.self, at: file) },
      save: { SharedFile.write($0, to: file) },
      photoURL: { directory.appending(path: "Couple/photo-\($0).jpg") }
    )
    // A starter couple saved by init reaches the widgets before they next read it.
    SharedFile.flush()
  }
}
