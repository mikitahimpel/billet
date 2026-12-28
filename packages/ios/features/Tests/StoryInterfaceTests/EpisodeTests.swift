import Foundation
import Testing

@testable import StoryInterface

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

@Suite struct EpisodeCatalogTests {
  @Test func everyShippedEpisodeLoadsAndValidates() throws {
    #expect(!EpisodeCatalog.files.isEmpty)
    for name in EpisodeCatalog.files {
      let episode = try EpisodeCatalog.load(name)
      #expect(episode.id == name)
    }
    #expect(EpisodeCatalog.all.count == EpisodeCatalog.files.count)
  }

  @Test func theFishPlushHasFiveBeatsAndThreeSuspects() throws {
    let episode = try EpisodeCatalog.load("fish-plush")
    #expect(episode.beats.count == 5)
    #expect(episode.suspects.map(\.id) == ["vacuum", "crow", "draft"])
    #expect(episode.culprit == "crow")
  }

  @Test func theCasebookPlaysFiveEpisodesInOrderAndEndsOnTheCat() throws {
    let casebook = try #require(EpisodeCatalog.casebook)
    #expect(
      casebook.episodes.map(\.id) == [
        "fish-plush", "red-ribbon", "night-lamp", "parcel", "big-night",
      ])
    #expect(casebook.episodes.last?.culprit == "cat")
    let souvenirs = casebook.episodes.map(\.souvenir.id)
    #expect(Set(souvenirs).count == souvenirs.count)
  }

  /// Every line a pair reads, in every episode and the finale.
  private func everyLine() throws -> [String] {
    let casebook = try #require(EpisodeCatalog.casebook)
    let finale: [String] = [casebook.title, casebook.finale.title] + casebook.finale.lines
    return finale + casebook.episodes.flatMap(lines(of:))
  }

  private func lines(of episode: Episode) -> [String] {
    let heading: [String] = [episode.title, episode.teaser, episode.opening, episode.ask]
    let beats: [String] = episode.beats.flatMap { beat -> [String] in
      beat.halves.map(\.text) + [beat.title, beat.place, beat.together]
    }
    let suspects: [String] = episode.suspects.flatMap { [$0.name, $0.blurb] }
    let verdicts = episode.ending.verdicts
    let ending: [String] =
      episode.ending.lines + [episode.ending.title, verdicts.both, verdicts.one, verdicts.none]
    let souvenir: [String] = [episode.souvenir.name, episode.souvenir.note]
    return heading + beats + suspects + ending + souvenir
  }

  @Test func theWritingNamesNobodyByPronoun() throws {
    for line in try everyLine() {
      let words = line.lowercased().split { !$0.isLetter }.map(String.init)
      #expect(Set(words).isDisjoint(with: ["she", "her", "he", "him", "his", "hers"]), "\(line)")
    }
  }

  @Test func theOnlyPlaceholdersAreTheCatAndThePartner() throws {
    for line in try everyLine() {
      let left = line.replacingOccurrences(of: "{cat}", with: "")
        .replacingOccurrences(of: "{partner}", with: "")
      #expect(!left.contains("{") && !left.contains("}"), "\(line)")
    }
  }

  @Test func everySymbolIsOneTheSystemDraws() throws {
    let casebook = try #require(EpisodeCatalog.casebook)
    let symbols = casebook.episodes.flatMap { episode in
      episode.beats.flatMap { $0.halves.map(\.symbol) } + [episode.souvenir.symbol]
    }
    for symbol in symbols {
      #expect(Self.systemDraws(symbol), "\(symbol)")
    }
  }

  /// Linux has no symbol set to ask, so every name passes there; the Mac and the app check them.
  private static func systemDraws(_ symbol: String) -> Bool {
    #if canImport(UIKit)
      UIImage(systemName: symbol) != nil
    #elseif canImport(AppKit)
      NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil
    #else
      true
    #endif
  }

  @Test func aCasebookNeedsEpisodesEachOnce() throws {
    let episode = try EpisodeCatalog.load("fish-plush")
    let finale = Casebook.Finale(title: "The end", lines: ["That's all."])
    #expect(throws: Casebook.Problem.empty) {
      try Casebook(title: "Cases", episodes: [], finale: finale)
    }
    #expect(throws: Casebook.Problem.duplicateEpisode("fish-plush")) {
      try Casebook(title: "Cases", episodes: [episode, episode], finale: finale)
    }
    #expect(throws: Casebook.Problem.emptyText) {
      try Casebook(title: "Cases", episodes: [episode], finale: .init(title: "End", lines: []))
    }
  }

  @Test func theCatAndPartnerAreFilledIn() {
    #expect(Episode.filled("{cat} and {partner}", cat: "Mochi", partner: "Leo") == "Mochi and Leo")
  }

  private func sample(_ change: (inout [String: Any]) -> Void) throws -> Episode {
    var object = try #require(
      try JSONSerialization.jsonObject(
        with: JSONEncoder().encode(EpisodeCatalog.load("fish-plush"))) as? [String: Any])
    change(&object)
    return try JSONDecoder().decode(
      Episode.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test func aBadEpisodeIsRefused() throws {
    #expect(throws: Episode.Problem.beats(4)) {
      try sample { $0["beats"] = Array(($0["beats"] as! [Any]).dropLast()) }.validate()
    }
    #expect(throws: Episode.Problem.unknownCulprit("cat")) {
      try sample { $0["culprit"] = "cat" }.validate()
    }
    #expect(throws: Episode.Problem.emptyText("fish-plush")) {
      try sample { $0["teaser"] = " " }.validate()
    }
    #expect(throws: Episode.Problem.badID("Fish Plush")) {
      try sample { $0["id"] = "Fish Plush" }.validate()
    }
  }
}
