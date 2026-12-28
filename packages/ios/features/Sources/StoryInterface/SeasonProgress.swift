import Foundation

/// Where a pair stands in the whole casebook, folded from both partners' marks. Pure, like
/// `CaseProgress`: an episode opens on the room day after both partners named a suspect in the one
/// before, so the pair always has a next case to look forward to and nothing is lost by waiting.
public struct SeasonProgress: Equatable, Sendable {
  public enum Chapter: Equatable, Sendable {
    /// The episode at this index is the one to play, or its ending waits to be heard.
    case playing(Int)
    /// This phone has heard the ending at `finished`; the next case opens on `opensOn`.
    case between(finished: Int, opensOn: Date)
    /// Every ending is heard on this phone.
    case finale
  }

  public let cases: [CaseProgress]
  public let chapter: Chapter

  public init(
    casebook: Casebook, mine: [CaseMark], partner: [CaseMark], now: Date, calendar: Calendar
  ) {
    let cases = casebook.episodes.map {
      CaseProgress(episode: $0, mine: mine, partner: partner, now: now, calendar: calendar)
    }
    self.cases = cases
    chapter = Self.chapter(cases, marks: mine + partner, now: now, calendar: calendar)
  }

  /// The episode the file opens on: the one in play, or the one just finished. Nil at the finale.
  public var focus: Int? {
    switch chapter {
    case .playing(let index): index
    case .between(let finished, _): finished
    case .finale: nil
    }
  }

  /// Episodes whose ending this phone has heard, which can be read again.
  public var told: [Int] {
    cases.indices.filter { cases[$0].isSolved }
  }

  /// The souvenir of the last episode this phone has heard the ending of.
  public var latestSouvenir: Episode.Souvenir? {
    told.last.map { cases[$0].episode.souvenir }
  }

  private static func chapter(
    _ cases: [CaseProgress], marks: [CaseMark], now: Date, calendar: Calendar
  ) -> Chapter {
    for (index, progress) in cases.enumerated() {
      switch progress.stage {
      case .told:
        continue
      case .readyToTell:
        return .playing(index)
      case .clues, .naming, .named:
        guard index > 0, let solvedAt = bothNamed(cases[index - 1].episode, marks) else {
          return .playing(index)
        }
        // A mark in the episode means a phone already saw it open, so it stays open on this one.
        let started = marks.contains { $0.episode == progress.episode.id }
        let opens = calendar.date(
          byAdding: .day, value: 1, to: calendar.startOfDay(for: solvedAt))
        guard let opens, now < opens, !started else { return .playing(index) }
        return .between(finished: index - 1, opensOn: opens)
      }
    }
    return .finale
  }

  /// When the later of the two names in `episode` came in. A partner's name reaches this phone
  /// only once its own is in, so two names here mean both are.
  private static func bothNamed(_ episode: Episode, _ marks: [CaseMark]) -> Date? {
    let names = marks.filter { $0.episode == episode.id && $0.kind == .named }
    guard names.count >= 2 else { return nil }
    return names.map(\.at).max()
  }
}
