/// The seven days a recap covers, Monday to Sunday in the couple's time zone, as `YYYY-MM-DD`.
public struct RecapWeek: Codable, Hashable, Sendable {
  public let first: String
  public let last: String

  public init(first: String, last: String) {
    self.first = first
    self.last = last
  }
}

/// The pair's totals for the week, never split by partner. A row whose count is 0 is left out.
public struct RecapCounts: Codable, Hashable, Sendable {
  public let drawings: Int
  public let photos: Int
  public let words: Int
  public let games: Int
  public let care: Int
  public let pieces: Int
  public let daysTogether: Int
  public let quizzes: Int

  public init(
    drawings: Int, photos: Int, words: Int, games: Int, care: Int, pieces: Int,
    daysTogether: Int, quizzes: Int
  ) {
    self.drawings = drawings
    self.photos = photos
    self.words = words
    self.games = games
    self.care = care
    self.pieces = pieces
    self.daysTogether = daysTogether
    self.quizzes = quizzes
  }

  public var notes: Int { drawings + photos + words }
}

public enum RecapNoteKind: String, Codable, Hashable, Sendable {
  case drawing = "Drawing"
  case photo = "Photo"
  case text = "Text"
}

/// One thing noticed about the week, as data: the app writes the line.
public enum RecapInsight: Codable, Hashable, Sendable {
  /// ISO weekday: 1 is Monday.
  case busiestEvening(weekday: Int)
  /// A game id the app names, as in the Inbox.
  case topGame(game: String, rounds: Int)
  case mostNotes(notes: Int)
  case noteKind(RecapNoteKind)

  private enum CodingKeys: String, CodingKey {
    case tag = "_tag"
    case weekday
    case game
    case rounds
    case notes
    case kind
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let tag = try container.decode(String.self, forKey: .tag)
    switch tag {
    case "BusiestEvening":
      let weekday = try container.decode(Int.self, forKey: .weekday)
      guard (1...7).contains(weekday) else {
        throw DecodingError.dataCorruptedError(
          forKey: .weekday, in: container, debugDescription: "weekday runs from 1 to 7")
      }
      self = .busiestEvening(weekday: weekday)
    case "TopGame":
      self = .topGame(
        game: try container.decode(String.self, forKey: .game),
        rounds: try container.decode(Int.self, forKey: .rounds))
    case "MostNotes":
      self = .mostNotes(notes: try container.decode(Int.self, forKey: .notes))
    case "NoteKind":
      self = .noteKind(try container.decode(RecapNoteKind.self, forKey: .kind))
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .tag, in: container, debugDescription: "unknown _tag \(tag)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .busiestEvening(let weekday):
      try container.encode("BusiestEvening", forKey: .tag)
      try container.encode(weekday, forKey: .weekday)
    case .topGame(let game, let rounds):
      try container.encode("TopGame", forKey: .tag)
      try container.encode(game, forKey: .game)
      try container.encode(rounds, forKey: .rounds)
    case .mostNotes(let notes):
      try container.encode("MostNotes", forKey: .tag)
      try container.encode(notes, forKey: .notes)
    case .noteKind(let kind):
      try container.encode("NoteKind", forKey: .tag)
      try container.encode(kind, forKey: .kind)
    }
  }
}

/// The insights are Plus, decided by the server.
public enum RecapInsights: Codable, Hashable, Sendable {
  /// Plus is not on offer to this phone: the card says nothing about it.
  case closed
  /// The pair has no Plus: the card offers it with a quiet row.
  case offered
  /// The lines to show, in order; a line this build can't read is left out.
  case active(lines: [RecapInsight])

  private enum CodingKeys: String, CodingKey {
    case tag = "_tag"
    case lines
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let tag = try container.decode(String.self, forKey: .tag)
    switch tag {
    case "Closed": self = .closed
    case "Offered": self = .offered
    case "Active":
      self = .active(lines: try container.decodeLossyArray(RecapInsight.self, forKey: .lines))
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .tag, in: container, debugDescription: "unknown _tag \(tag)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .closed:
      try container.encode("Closed", forKey: .tag)
    case .offered:
      try container.encode("Offered", forKey: .tag)
    case .active(let lines):
      try container.encode("Active", forKey: .tag)
      try container.encode(lines, forKey: .lines)
    }
  }
}

/// `GET /v1/recap`: the pair's last complete week.
public enum WeeklyRecapResponse: Codable, Hashable, Sendable {
  case ready(week: RecapWeek, counts: RecapCounts, insights: RecapInsights)
  /// Too little was done together to make a card: none is shown.
  case quiet(week: RecapWeek)

  private enum CodingKeys: String, CodingKey {
    case tag = "_tag"
    case week
    case counts
    case insights
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let tag = try container.decode(String.self, forKey: .tag)
    let week = try container.decode(RecapWeek.self, forKey: .week)
    switch tag {
    case "Ready":
      self = .ready(
        week: week,
        counts: try container.decode(RecapCounts.self, forKey: .counts),
        insights: try container.decode(RecapInsights.self, forKey: .insights))
    case "Quiet":
      self = .quiet(week: week)
    default:
      throw DecodingError.dataCorruptedError(
        forKey: .tag, in: container, debugDescription: "unknown _tag \(tag)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .ready(let week, let counts, let insights):
      try container.encode("Ready", forKey: .tag)
      try container.encode(week, forKey: .week)
      try container.encode(counts, forKey: .counts)
      try container.encode(insights, forKey: .insights)
    case .quiet(let week):
      try container.encode("Quiet", forKey: .tag)
      try container.encode(week, forKey: .week)
    }
  }
}
