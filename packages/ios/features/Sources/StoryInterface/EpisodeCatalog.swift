import Foundation

/// The casebook this build ships. A new episode is a JSON file in `Resources` and its name in
/// `casebook.json`, in the order a pair plays them.
public enum EpisodeCatalog {
  public static let casebookFile = "casebook"

  /// The episode files `casebook.json` lists, in order; empty when it cannot be read.
  public static var files: [String] {
    (try? manifest())?.episodes ?? []
  }

  /// Every shipped episode, in the order a pair plays them. A file that fails to decode or validate
  /// is a build error, caught by the catalog test, never a crash in the field: it is left out.
  public static var all: [Episode] {
    files.compactMap { try? load($0) }
  }

  /// The casebook with every episode that loads, or nil when there is none to play.
  public static var casebook: Casebook? {
    guard let manifest = try? manifest() else { return nil }
    return try? Casebook(manifest: manifest, episodes: all)
  }

  public static func load(_ name: String) throws -> Episode {
    let episode = try JSONDecoder().decode(Episode.self, from: data(name))
    try episode.validate()
    return episode
  }

  public static func manifest() throws -> Casebook.Manifest {
    try JSONDecoder().decode(Casebook.Manifest.self, from: data(casebookFile))
  }

  public static func episode(_ id: String) -> Episode? { all.first { $0.id == id } }

  private static func data(_ name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try Data(contentsOf: url)
  }
}
