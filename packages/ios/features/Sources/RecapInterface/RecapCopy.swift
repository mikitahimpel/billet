import Foundation
import Wire

/// One count on the recap's sheet: its words, its number and its mark.
public struct RecapRow: Equatable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let count: Int
  public let symbol: String

  public init(id: String, title: String, count: Int, symbol: String) {
    self.id = id
    self.title = title
    self.count = count
    self.symbol = symbol
  }
}

/// The recap's words (docs/weekly-recap.md#copy). Every line is about the two of you together:
/// no count per partner, no score, nothing about what didn't happen (`RecapCopyTests`).
public enum RecapCopy {
  public static let title = "Your week"
  public static let open = "Open"
  public static let failed = "Couldn't load your week."
  public static let footer = "Counted for the two of you together."
  public static let insightsHeader = "What we noticed"
  public static let offer = "A few plain things about your week, with Ourio Plus."
  public static let seePlus = "See Ourio Plus"

  /// The card's line: the first two counts that are not 0, of notes, games, care and days.
  public static func cardLine(_ counts: RecapCounts, cat: String) -> String {
    let parts = [
      counted(counts.notes, one: "note", many: "notes"),
      counted(counts.games, one: "game", many: "games"),
      care(counts.care, cat: cat),
      counted(counts.daysTogether, one: "day together", many: "days together"),
    ].compactMap { $0 }
    let line = parts.prefix(2).joined(separator: " and ")
    return line.prefix(1).uppercased() + line.dropFirst() + "."
  }

  /// The sheet's rows, in order, leaving out every count of 0.
  public static func rows(_ counts: RecapCounts, cat: String) -> [RecapRow] {
    [
      RecapRow(id: "drawings", title: "Drawings", count: counts.drawings, symbol: "scribble"),
      RecapRow(id: "photos", title: "Photos", count: counts.photos, symbol: "photo"),
      RecapRow(id: "words", title: "Notes in words", count: counts.words, symbol: "text.quote"),
      RecapRow(
        id: "games", title: "Games played", count: counts.games, symbol: "gamecontroller.fill"),
      RecapRow(id: "care", title: "Time with \(cat)", count: counts.care, symbol: "pawprint.fill"),
      RecapRow(
        id: "pieces", title: "New pieces for the room", count: counts.pieces, symbol: "sofa.fill"),
      RecapRow(
        id: "days", title: "Days you were both here", count: counts.daysTogether,
        symbol: "calendar"),
      RecapRow(
        id: "quizzes", title: "Couple quiz answered together", count: counts.quizzes,
        symbol: "bubble.left.and.bubble.right.fill"),
    ].filter { $0.count > 0 }
  }

  /// One insight's line. `gameTitle` names a game the app knows, as the Inbox does.
  public static func line(_ insight: RecapInsight, gameTitle: (String) -> String?) -> String {
    switch insight {
    case .busiestEvening(let weekday):
      return "\(weekdays[(weekday - 1) % 7]) evening was your busiest."
    case .topGame(let game, let rounds):
      let name = gameTitle(game) ?? games[game] ?? readable(game)
      return "The game you played most: \(name), \(rounds) rounds."
    case .mostNotes:
      return "Your most notes in three weeks."
    case .noteKind(let kind):
      return "Most of your notes were \(kindWords(kind))."
    }
  }

  /// "21–27 December", or "29 December – 4 January" across two months.
  public static func weekRange(_ week: RecapWeek) -> String {
    guard let first = DayParts(week.first), let last = DayParts(week.last) else {
      return "\(week.first) – \(week.last)"
    }
    if first.month == last.month {
      return "\(first.day)–\(last.day) \(months[last.month - 1])"
    }
    return "\(first.day) \(months[first.month - 1]) – \(last.day) \(months[last.month - 1])"
  }

  private static let weekdays = [
    "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
  ]

  private static let months = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December",
  ]

  /// The games that are not the cat's, by the server's ids.
  private static let games = [
    "draw-guess": "Draw & guess",
    "who-knows-who": "Who knows who",
    "mischief": "Mischief",
    "sudoku": "Sudoku for two",
    "shelf": "A way up",
    "keys": "Two keys",
    "checkers": "Checkers",
    "kitchen": "Kitchen",
  ]

  private static func kindWords(_ kind: RecapNoteKind) -> String {
    switch kind {
    case .drawing: "drawings"
    case .photo: "photos"
    case .text: "written words"
    }
  }

  private static func counted(_ count: Int, one: String, many: String) -> String? {
    switch count {
    case 0: nil
    case 1: "1 \(one)"
    default: "\(count) \(many)"
    }
  }

  private static func care(_ count: Int, cat: String) -> String? {
    switch count {
    case 0: nil
    case 1: "once with \(cat)"
    default: "\(count) times with \(cat)"
    }
  }

  private static func readable(_ id: String) -> String {
    let words = id.replacingOccurrences(of: "-", with: " ")
    return words.prefix(1).uppercased() + words.dropFirst()
  }

  private struct DayParts {
    let month: Int
    let day: Int

    init?(_ text: String) {
      let parts = text.split(separator: "-").compactMap { Int($0) }
      guard parts.count == 3, (1...12).contains(parts[1]) else { return nil }
      month = parts[1]
      day = parts[2]
    }
  }
}
