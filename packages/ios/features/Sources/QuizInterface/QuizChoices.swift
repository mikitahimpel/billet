import Foundation
import Wire

/// A row of a question page: an option, or a point of a scale.
public struct QuizChoiceRow: Equatable, Sendable {
  public let id: String
  public let label: String
}

/// What a tap on a row does to the choice on a question page.
public enum QuizChoices {
  public static func rows(_ question: QuizQuestion) -> [QuizChoiceRow] {
    switch question.kind {
    case .single(let options), .multi(let options, _, _):
      return options.map { QuizChoiceRow(id: $0.id, label: $0.label) }
    case .scale(let low, let high, let points):
      return (1...max(points, 1)).map { value in
        QuizChoiceRow(
          id: String(value),
          label: QuizCopy.point(value, points: points, low: low, high: high))
      }
    }
  }

  /// A single choice or a point replaces the last one; a multi choice adds or removes the row,
  /// and adds nothing past its `max`.
  public static func toggled(
    _ choice: QuizAnswer?, row: QuizChoiceRow, kind: QuizQuestion.Kind
  ) -> QuizAnswer? {
    switch kind {
    case .single:
      return .single(option: row.id)
    case .scale:
      return Int(row.id).map { .scale(value: $0) }
    case .multi(_, _, let max):
      var picked: [String] = []
      if case .multi(let options) = choice { picked = options }
      if let index = picked.firstIndex(of: row.id) {
        picked.remove(at: index)
      } else if picked.count < max {
        picked.append(row.id)
      }
      return picked.isEmpty ? nil : .multi(options: picked)
    }
  }

  public static func isChosen(_ row: QuizChoiceRow, in choice: QuizAnswer?) -> Bool {
    switch choice {
    case .single(let option): option == row.id
    case .multi(let options): options.contains(row.id)
    case .scale(let value): String(value) == row.id
    case nil: false
    }
  }

  /// Whether "Continue" may send the choice: something chosen, and a multi choice's `min` met.
  public static func isComplete(_ choice: QuizAnswer?, kind: QuizQuestion.Kind) -> Bool {
    switch kind {
    case .single:
      if case .single = choice { return true }
      return false
    case .scale:
      if case .scale = choice { return true }
      return false
    case .multi(_, let min, _):
      if case .multi(let options) = choice { return options.count >= min }
      return false
    }
  }
}
