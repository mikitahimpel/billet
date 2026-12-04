import Foundation

// The quiz in the Us tab (`quiz-api` and `quiz-pack` in `@billet/contracts-flows`). Every route
// answers 404 while the `pair-report` flag is off for the caller. Topics are plain strings, so a
// later pack about a new topic still decodes on this build.

public struct QuizOption: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let label: String

  public init(id: String, label: String) {
    self.id = id
    self.label = label
  }
}

/// A question as the app shows it, without the reading's talk line or idea.
public struct QuizQuestion: Codable, Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable {
    case single(options: [QuizOption])
    /// Pick at least `min` and at most `max`.
    case multi(options: [QuizOption], min: Int, max: Int)
    /// Points `1...points`, `low` at 1 and `high` at `points`.
    case scale(low: String, high: String, points: Int)
  }

  public let id: String
  public let topic: String
  public let question: String
  public let kind: Kind

  public init(id: String, topic: String, question: String, kind: Kind) {
    self.id = id
    self.topic = topic
    self.question = question
    self.kind = kind
  }

  private enum CodingKeys: String, CodingKey {
    case tag = "_tag"
    case id, topic, question, options, min, max, low, high, points
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    topic = try container.decode(String.self, forKey: .topic)
    question = try container.decode(String.self, forKey: .question)
    let tag = try container.decode(String.self, forKey: .tag)
    switch tag {
    case "SingleChoice":
      kind = .single(options: try container.decode([QuizOption].self, forKey: .options))
    case "MultiChoice":
      kind = .multi(
        options: try container.decode([QuizOption].self, forKey: .options),
        min: try container.decode(Int.self, forKey: .min),
        max: try container.decode(Int.self, forKey: .max))
    case "Scale":
      kind = .scale(
        low: try container.decode(String.self, forKey: .low),
        high: try container.decode(String.self, forKey: .high),
        points: try container.decode(Int.self, forKey: .points))
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .tag, in: container, debugDescription: "unknown _tag \(tag)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(topic, forKey: .topic)
    try container.encode(question, forKey: .question)
    switch kind {
    case .single(let options):
      try container.encode("SingleChoice", forKey: .tag)
      try container.encode(options, forKey: .options)
    case .multi(let options, let min, let max):
      try container.encode("MultiChoice", forKey: .tag)
      try container.encode(options, forKey: .options)
      try container.encode(min, forKey: .min)
      try container.encode(max, forKey: .max)
    case .scale(let low, let high, let points):
      try container.encode("Scale", forKey: .tag)
      try container.encode(low, forKey: .low)
      try container.encode(high, forKey: .high)
      try container.encode(points, forKey: .points)
    }
  }
}

/// One person's answer to one question, by the question's kind.
public enum QuizAnswer: Codable, Hashable, Sendable {
  case single(option: String)
  case multi(options: [String])
  case scale(value: Int)

  private enum CodingKeys: String, CodingKey {
    case tag = "_tag"
    case option, options, value
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let tag = try container.decode(String.self, forKey: .tag)
    switch tag {
    case "Single": self = .single(option: try container.decode(String.self, forKey: .option))
    case "Multi": self = .multi(options: try container.decode([String].self, forKey: .options))
    case "Scale": self = .scale(value: try container.decode(Int.self, forKey: .value))
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .tag, in: container, debugDescription: "unknown _tag \(tag)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .single(let option):
      try container.encode("Single", forKey: .tag)
      try container.encode(option, forKey: .option)
    case .multi(let options):
      try container.encode("Multi", forKey: .tag)
      try container.encode(options, forKey: .options)
    case .scale(let value):
      try container.encode("Scale", forKey: .tag)
      try container.encode(value, forKey: .value)
    }
  }
}

/// Answers by question id. A skipped question is absent.
public typealias QuizAnswers = [String: QuizAnswer]

public struct PairQuiz: Codable, Hashable, Sendable {
  public let slug: String
  public let version: Int
  public let title: String
  public let questions: [QuizQuestion]

  public init(slug: String, version: Int, title: String, questions: [QuizQuestion]) {
    self.slug = slug
    self.version = version
    self.title = title
    self.questions = questions
  }
}

/// Both answers to a question as labels, from this phone's side. An empty list was skipped;
/// `matched` is nil unless both answered.
public struct SideBySideRow: Codable, Hashable, Sendable, Identifiable {
  public let step: String
  public let topic: String
  public let question: String
  public let mine: [String]
  public let partner: [String]
  public let matched: Bool?

  public var id: String { step }

  public init(
    step: String, topic: String, question: String, mine: [String], partner: [String],
    matched: Bool?
  ) {
    self.step = step
    self.topic = topic
    self.question = question
    self.mine = mine
    self.partner = partner
    self.matched = matched
  }
}

/// The free part: "same on `matched` of `total`" and every question with both answers.
public struct SideBySide: Codable, Hashable, Sendable {
  public let matched: Int
  public let total: Int
  public let questions: [SideBySideRow]

  public init(matched: Int, total: Int, questions: [SideBySideRow]) {
    self.matched = matched
    self.total = total
    self.questions = questions
  }
}

public struct ReadingTheme: Codable, Hashable, Sendable, Identifiable {
  public let topic: String
  public let matched: Int
  public let total: Int
  public let line: String

  public var id: String { topic }

  public init(topic: String, matched: Int, total: Int, line: String) {
    self.topic = topic
    self.matched = matched
    self.total = total
    self.line = line
  }
}

public struct ReadingDifference: Codable, Hashable, Sendable, Identifiable {
  public let step: String
  public let topic: String
  public let question: String
  public let mine: [String]
  public let partner: [String]
  public let talk: String
  public let idea: String

  public var id: String { step }

  public init(
    step: String, topic: String, question: String, mine: [String], partner: [String],
    talk: String, idea: String
  ) {
    self.step = step
    self.topic = topic
    self.question = question
    self.mine = mine
    self.partner = partner
    self.talk = talk
    self.idea = idea
  }
}

/// The Plus part of the quiz: a line per theme and, where the answers differ, something to talk
/// about and an idea to try.
public struct Reading: Codable, Hashable, Sendable {
  public let themes: [ReadingTheme]
  public let differences: [ReadingDifference]

  public init(themes: [ReadingTheme], differences: [ReadingDifference]) {
    self.themes = themes
    self.differences = differences
  }
}

public enum QuizProgress: String, Codable, Hashable, Sendable {
  case none
  case answered
}

/// `active`: the pair has Plus and the reading comes with the answers. `offered`: Plus is on sale
/// to this phone, so the app shows what the reading holds. `closed`: no Plus card at all.
public enum QuizPlus: String, Codable, Hashable, Sendable {
  case active
  case offered
  case closed
}

/// `free`: anyone may answer. `plus`: answering needs Plus. The reading always needs Plus.
public enum QuizPackAccess: String, Codable, Hashable, Sendable {
  case free
  case plus
}

public struct QuizPackEntry: Codable, Hashable, Sendable, Identifiable {
  public let slug: String
  public let version: Int
  public let title: String
  public let line: String
  public let questions: Int
  public let access: QuizPackAccess
  public let mine: QuizProgress
  public let partner: QuizProgress

  public var id: String { slug }

  public init(
    slug: String, version: Int, title: String, line: String, questions: Int,
    access: QuizPackAccess, mine: QuizProgress, partner: QuizProgress
  ) {
    self.slug = slug
    self.version = version
    self.title = title
    self.line = line
    self.questions = questions
    self.access = access
    self.mine = mine
    self.partner = partner
  }
}

/// `GET /v1/quiz`.
public struct QuizCatalogResponse: Codable, Hashable, Sendable {
  public let packs: [QuizPackEntry]
  public let paired: Bool
  public let plus: QuizPlus

  public init(packs: [QuizPackEntry], paired: Bool, plus: QuizPlus) {
    self.packs = packs
    self.paired = paired
    self.plus = plus
  }
}

/// `GET /v1/quiz/packs/<slug>` and the answer of every quiz `POST`. `mine` is nil until this phone
/// answers; once both answered the answers are `locked` and `sideBySide` is there, and `reading`
/// while `plus` is `active`.
public struct QuizPackResponse: Codable, Hashable, Sendable {
  public let quiz: PairQuiz
  public let access: QuizPackAccess
  public let paired: Bool
  public let plus: QuizPlus
  public let mine: QuizAnswers?
  public let partner: QuizProgress
  public let locked: Bool
  public let sideBySide: SideBySide?
  public let reading: Reading?

  public init(
    quiz: PairQuiz, access: QuizPackAccess, paired: Bool, plus: QuizPlus, mine: QuizAnswers?,
    partner: QuizProgress, locked: Bool, sideBySide: SideBySide?, reading: Reading?
  ) {
    self.quiz = quiz
    self.access = access
    self.paired = paired
    self.plus = plus
    self.mine = mine
    self.partner = partner
    self.locked = locked
    self.sideBySide = sideBySide
    self.reading = reading
  }
}

/// `POST /v1/quiz/answers`: 409 once both answered or for an older version, 403 for a Plus pack
/// without Plus.
public struct SaveQuizAnswersRequest: Codable, Hashable, Sendable {
  public let pack: String
  public let version: Int
  public let answers: QuizAnswers

  public init(pack: String, version: Int, answers: QuizAnswers) {
    self.pack = pack
    self.version = version
    self.answers = answers
  }
}

/// `POST /v1/quiz/restart` and `POST /v1/quiz/answers/delete`.
public struct QuizPackRequest: Codable, Hashable, Sendable {
  public let pack: String

  public init(pack: String) {
    self.pack = pack
  }
}
