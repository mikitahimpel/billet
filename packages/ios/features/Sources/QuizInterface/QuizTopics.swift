import Foundation

/// A theme's title in the reading. A topic this build doesn't know, from a later pack, reads as its
/// own words with dashes as spaces.
public enum QuizTopics {
  public static func title(_ topic: String) -> String {
    switch topic {
    case "evenings": "Evenings"
    case "weekends": "Weekends"
    case "home": "Home"
    case "plans": "Plans"
    case "little-things": "Little things"
    case "trips": "Trips"
    case "future": "The years ahead"
    default: QuizCopy.sentence(startingWith: topic.replacingOccurrences(of: "-", with: " "))
    }
  }
}
