import RecapInterface
import Testing
import Wire

struct RecapCopyTests {
  static func counts(
    drawings: Int = 0, photos: Int = 0, words: Int = 0, games: Int = 0, care: Int = 0,
    pieces: Int = 0, days: Int = 0, quizzes: Int = 0
  ) -> RecapCounts {
    RecapCounts(
      drawings: drawings, photos: photos, words: words, games: games, care: care, pieces: pieces,
      daysTogether: days, quizzes: quizzes)
  }

  static let insights: [RecapInsight] = [
    .busiestEvening(weekday: 4), .topGame(game: "draw-guess", rounds: 6), .mostNotes(notes: 11),
    .noteKind(.drawing), .noteKind(.photo), .noteKind(.text),
  ]

  @Test func theCardNamesTheFirstTwoCountsThatAreNotZero() {
    #expect(
      RecapCopy.cardLine(Self.counts(drawings: 5, words: 7, games: 9), cat: "Mochi")
        == "12 notes and 9 games.")
    #expect(
      RecapCopy.cardLine(Self.counts(care: 14, days: 5), cat: "Mochi")
        == "14 times with Mochi and 5 days together.")
    #expect(RecapCopy.cardLine(Self.counts(care: 1), cat: "Mochi") == "Once with Mochi.")
    #expect(RecapCopy.cardLine(Self.counts(days: 1), cat: "Mochi") == "1 day together.")
  }

  @Test func theSheetLeavesOutEveryCountOfZero() {
    let rows = RecapCopy.rows(Self.counts(photos: 2, pieces: 1, quizzes: 1), cat: "Mochi")
    #expect(rows.map(\.id) == ["photos", "pieces", "quizzes"])
    #expect(rows.allSatisfy { $0.count > 0 })
  }

  @Test func insightsReadAsTheDesignWritesThem() {
    let lines = Self.insights.map { RecapCopy.line($0, gameTitle: { _ in nil }) }
    #expect(
      lines == [
        "Thursday evening was your busiest.",
        "The game you played most: Draw & guess, 6 rounds.",
        "Your most notes in three weeks.",
        "Most of your notes were drawings.",
        "Most of your notes were photos.",
        "Most of your notes were written words.",
      ])
    #expect(
      RecapCopy.line(.topGame(game: "laser", rounds: 2), gameTitle: { _ in "Laser dot" }).contains(
        "Laser dot"))
    #expect(
      RecapCopy.line(.topGame(game: "new-game", rounds: 2), gameTitle: { _ in nil }).contains(
        "New game"))
  }

  @Test func theWeekReadsAsItsDays() {
    #expect(
      RecapCopy.weekRange(RecapWeek(first: "2026-12-21", last: "2026-12-27")) == "21–27 December")
    #expect(
      RecapCopy.weekRange(RecapWeek(first: "2026-12-28", last: "2027-01-03"))
        == "28 December – 3 January")
  }

  /// docs/weekly-recap.md#kind-rules: no comparison between partners, no score, no guilt, no
  /// streak loss.
  @Test func noLineBlamesComparesOrCountsWhatDidNotHappen() {
    let bannedWords: Set<String> = [
      "only", "just", "still", "less", "fewer", "missed", "streak", "should", "forget", "she", "he",
      "her", "his", "than", "score", "lost",
    ]
    let bannedPhrases = ["try to", "%", "of 7"]
    let full = Self.counts(
      drawings: 1, photos: 1, words: 1, games: 1, care: 1, pieces: 1, days: 1, quizzes: 1)
    let lines =
      [
        RecapCopy.title, RecapCopy.footer, RecapCopy.insightsHeader, RecapCopy.offer,
        RecapCopy.seePlus,
        RecapCopy.cardLine(full, cat: "Mochi"),
      ]
      + RecapCopy.rows(full, cat: "Mochi").map(\.title)
      + Self.insights.map { RecapCopy.line($0, gameTitle: { _ in nil }) }
    for line in lines {
      let words = Set(line.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
      #expect(words.isDisjoint(with: bannedWords), "\(line)")
      for phrase in bannedPhrases {
        #expect(!line.lowercased().contains(phrase), "\(line) says \(phrase)")
      }
    }
  }
}
