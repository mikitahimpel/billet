import Foundation
import Testing

@testable import FeatureStory
@testable import StoryInterface

/// The case file across episodes: what it opens on between cases, at the finale, and reading a
/// finished case again.
@Suite struct CaseSeasonTests {
  typealias M = CaseMachine
  let casebook = EpisodeCatalog.casebook!
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }

  func solved(_ episode: Int, told: Bool) -> [CaseMark] {
    let data = casebook.episodes[episode]
    let beats = data.beats.map { CaseMark(episode: data.id, kind: .found, ref: $0.id, at: now) }
    let ending = CaseMark(episode: data.id, kind: .found, ref: Episode.endingRef, at: now)
    let named = CaseMark(episode: data.id, kind: .named, ref: data.culprit, at: now)
    return beats + [named] + (told ? [ending] : [])
  }

  func book(through last: Int, days: Int = 0) -> M.Book {
    let indices = Array(0...last)
    return M.Book(
      casebook: casebook, side: .first, mine: indices.flatMap { solved($0, told: true) },
      partner: indices.flatMap { solved($0, told: false) },
      now: now.addingTimeInterval(Double(days) * 86_400), calendar: calendar)
  }

  @Test func betweenCasesTheFileShowsTheOneJustFinished() {
    let waiting = book(through: 0)
    #expect(waiting.shown == 0)
    #expect(waiting.episode.id == "fish-plush")
    #expect(waiting.progress.isSolved)
    let opened = book(through: 0, days: 1)
    #expect(opened.shown == 1)
    #expect(opened.episode.id == "red-ribbon")
  }

  @Test func aFinishedCaseCanBeReadAgainAndLeftFromTheBar() {
    let current = book(through: 1, days: 1)
    #expect(current.shown == 2)
    let (past, _) = M.transition(.file(current), .reread(episode: 0))
    #expect(past.book?.episode.id == "fish-plush")
    let (clue, _) = M.transition(past, .lookCloser(beat: 3))
    #expect(clue.book?.held == 0)
    let (file, _) = M.transition(clue, .back)
    #expect(file.book?.episode.id == "fish-plush")
    let (back, _) = M.transition(file, .back)
    #expect(back == .file(current))
    #expect(M.transition(past, .dismissed).0 == .closed(current))
  }

  @Test func onlyAFinishedCaseCanBeReadAgain() {
    let current = M.State.file(book(through: 0, days: 1))
    #expect(M.transition(current, .reread(episode: 1)).0 == current)
    #expect(M.transition(current, .reread(episode: 4)).0 == current)
    #expect(M.transition(current, .reread(episode: 9)).0 == current)
  }

  @Test func theFinaleHasNoClueToLookAtAndEveryCaseToReread() {
    let finale = book(through: casebook.episodes.count - 1)
    #expect(finale.season.chapter == .finale)
    #expect(finale.shown == nil)
    let file = M.State.file(finale)
    #expect(M.transition(file, .lookCloser(beat: 0)).0 == file)
    #expect(M.transition(file, .nameSuspect).0 == file)
    #expect(M.transition(file, .watchEnding).0 == file)
    #expect(M.transition(file, .reread(episode: 4)).0.book?.episode.id == "big-night")
  }

  @Test func hearingTheLastEndingComesBackToTheFinale() {
    let last = casebook.episodes.count - 1
    var ready = book(through: last)
    ready.mine.removeLast()
    #expect(ready.season.chapter == .playing(last))
    let (ending, outputs) = M.transition(.file(ready), .watchEnding)
    #expect(outputs == [.mark(episode: "big-night", kind: .found, ref: Episode.endingRef)])
    let heard = book(through: last)
    let marks = M.Marks(mine: heard.mine, partner: heard.partner)
    let (told, _) = M.transition(ending, .marked(marks, at: now))
    #expect(told.book?.episode.id == "big-night")
    let (file, _) = M.transition(told, .back)
    #expect(file == .file(heard))
    #expect(file.book?.shown == nil)
  }

  @Test func aClueStaysInItsCaseWhenTheNextOneOpens() {
    let finished = book(through: 0)
    let (clue, _) = M.transition(.file(finished), .lookCloser(beat: 2))
    let nextDay = book(through: 0, days: 1)
    let marks = M.Marks(mine: nextDay.mine, partner: nextDay.partner)
    let (later, _) = M.transition(clue, .fetched(marks, at: nextDay.now))
    #expect(later.book?.episode.id == "fish-plush")
    let (file, _) = M.transition(later, .back)
    #expect(file.book?.episode.id == "red-ribbon")
  }
}
