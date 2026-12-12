import Foundation
import MoodInterface
import Persistence
import ProfileInterface
import Wire

/// Earns nothing, so nobody taps it for coins.
public typealias PartnerMood = CheckInMood

nonisolated extension PartnerMood {
  public var title: String {
    switch self {
    case .happy: "happy"
    case .sleepy: "sleepy"
    case .missing: "missing you"
    case .busy: "busy"
    }
  }
}

extension MoodStore {
  private static let file = "Couple/moods.json"

  /// The file in `directory`: the App Group the app, the widgets and the intents share.
  public convenience init(directory: URL) {
    let file = directory.appending(path: Self.file)
    self.init(
      load: { SharedFile.read([String: MoodCheckIn].self, at: file) },
      save: { SharedFile.write($0, to: file) }
    )
  }
}
