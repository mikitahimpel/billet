import Foundation
import Wire

/// The quiz's words (docs/plus-pair.md#screens-and-copy). `partner` is the partner's name on this
/// phone, or "your partner".
public enum QuizCopy {
  public static let disclaimer = "For fun, not science."
  public static let title = "Couple quiz"
  public static let fallbackPartner = "your partner"

  /// A sentence that starts with the partner reads "Your partner…" without a name.
  public static func sentence(startingWith partner: String) -> String {
    guard let first = partner.first else { return partner }
    return first.uppercased() + partner.dropFirst()
  }

  public static func cardLine(_ phase: QuizPhase, pack: QuizPackResponse, partner: String) -> String
  {
    switch phase {
    case .notStarted:
      "Ten questions each. See where your answers match."
    case .waiting:
      pack.paired
        ? "Waiting for \(partner)'s answers." : "Invite your partner to compare your answers."
    case .partnerDone: "\(sentence(startingWith: partner)) answered. Your turn."
    case .compared: pack.sideBySide.map(sameLine) ?? "You both answered."
    }
  }

  /// A question's picture, after its topic; an unknown topic gets the quiz's own bubble.
  public static func emoji(topic: String) -> String {
    switch topic {
    case "little-things": "💌"
    case "home": "🏡"
    case "plans": "🗓️"
    case "weekends": "☀️"
    case "evenings": "🌙"
    case "future": "🌱"
    case "trips": "🧳"
    default: "💬"
    }
  }

  public static let savedTitle = "Your answers are saved"

  public static func savedLine(paired: Bool, partner: String) -> String {
    paired
      ? "When \(partner) answers, you'll both see them side by side."
      : "Invite your partner to compare. Once they answer, you'll both see your answers side by side."
  }

  public static let you = "You"

  /// The partner under a small picture, where "Your partner" would not fit: their name, or
  /// "Partner".
  public static func shortName(_ partner: String) -> String {
    partner == fallbackPartner ? "Partner" : sentence(startingWith: partner)
  }
  public static let introTitle = "How alike are your answers?"
  public static let introLine =
    "Ten questions for each of you, answered on your own. You'll see where your answers match. It doesn't measure your relationship and it isn't a test of anyone's personality."

  public static let youAnswered = "You've answered"

  public static func partnerNotYet(_ partner: String) -> String {
    "\(sentence(startingWith: partner)) hasn't answered yet"
  }

  public static func cardButton(_ phase: QuizPhase) -> String {
    switch phase {
    case .notStarted: "Start"
    case .waiting: "See my answers"
    case .partnerDone: "Answer"
    case .compared: "Open"
    }
  }

  public static func sameLine(_ sides: SideBySide) -> String {
    "Same on \(sides.matched) of \(sides.total)."
  }

  public static func progress(_ index: Int, of total: Int) -> String {
    "\(index + 1) of \(total)"
  }

  /// A scale point as a row reads it: the ends carry their words.
  public static func point(_ value: Int, points: Int, low: String, high: String) -> String {
    if value == 1 { return "1 · \(low)" }
    if value == points { return "\(points) · \(high)" }
    return String(value)
  }

  /// One side of a compared question; a skipped one says so.
  public static func answer(_ labels: [String]) -> String {
    labels.isEmpty ? "Skipped" : labels.joined(separator: ", ")
  }
}
