import Foundation

/// The whole story a pair plays through: its episodes in order and the page that closes it.
/// Text may carry `{cat}` and `{partner}`, as an episode's does.
public struct Casebook: Equatable, Sendable {
  /// What `casebook.json` says: the title, the episode files in order and the finale.
  public struct Manifest: Codable, Equatable, Sendable {
    public let title: String
    public let episodes: [String]
    public let finale: Finale
  }

  public struct Finale: Codable, Equatable, Sendable {
    public let title: String
    public let lines: [String]
  }

  public enum Problem: Error, Equatable, Sendable {
    case empty
    case duplicateEpisode(String)
    case emptyText
  }

  public let title: String
  public let episodes: [Episode]
  public let finale: Finale

  public init(title: String, episodes: [Episode], finale: Finale) throws(Problem) {
    guard !episodes.isEmpty else { throw .empty }
    var seen = Set<String>()
    for episode in episodes where !seen.insert(episode.id).inserted {
      throw .duplicateEpisode(episode.id)
    }
    let texts = [title, finale.title] + finale.lines
    let blank = texts.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    if finale.lines.isEmpty || blank { throw .emptyText }
    self.title = title
    self.episodes = episodes
    self.finale = finale
  }

  public init(manifest: Manifest, episodes: [Episode]) throws(Problem) {
    try self.init(title: manifest.title, episodes: episodes, finale: manifest.finale)
  }
}
