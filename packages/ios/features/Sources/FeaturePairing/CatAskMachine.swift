import BilletKit
import Foundation

/// What the phone remembers of the cat asking for the partner. Days are counted in the phone's calendar
/// (`CatAsk.day(of:calendar:)`), so "once a day" follows the person's midnight.
public struct CatAskMemory: Codable, Equatable, Sendable {
  /// The first day this account was seen without a partner.
  public let since: Int
  public let lastAsked: Int?
  /// "Not now" in a row; an invite tapped starts the count over.
  public let declines: Int

  public init(since: Int, lastAsked: Int? = nil, declines: Int = 0) {
    self.since = since
    self.lastAsked = lastAsked
    self.declines = declines
  }

  /// Once a day while the person still says yes now and then; once a week after
  /// `CatAsk.patientAfter` "Not now"s in a row, so a person who waits on purpose is not pestered.
  var gap: Int { declines < CatAsk.patientAfter ? 1 : CatAsk.patientGap }

  func isDue(on day: Int) -> Bool {
    guard let lastAsked else { return day >= since }
    return day >= lastAsked + gap
  }

  func asked(on day: Int) -> CatAskMemory {
    CatAskMemory(since: since, lastAsked: day, declines: declines)
  }

  func declined() -> CatAskMemory {
    CatAskMemory(since: since, lastAsked: lastAsked, declines: declines + 1)
  }

  func accepted() -> CatAskMemory {
    CatAskMemory(since: since, lastAsked: lastAsked, declines: 0)
  }
}

/// A moment when the cat may ask: the app came to the front, or the person cared for the cat.
public struct CatAskMoment: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case opened
    case cared
  }

  public let kind: Kind
  public let day: Int
  /// An invite is out and has not run out: the cat waits with the person instead of asking.
  public let inviteOut: Bool

  public init(_ kind: Kind, day: Int, inviteOut: Bool) {
    self.kind = kind
    self.day = day
    self.inviteOut = inviteOut
  }
}

/// The cat asks an account without a partner to invite them: at most once a day, after the first
/// care of the day or on the open of a later day, and only when nothing else is on the screen. It is a
/// line beside the cat on Home, never a screen that opens by itself (docs/onboarding.md).
public enum CatAskMachine: Machine {
  public enum State: Equatable, Sendable {
    /// Paired, signed out or still onboarding: the cat has nobody to ask for.
    case off
    case quiet(CatAskMemory)
    /// A moment came while something covered Home; the cat asks once the screen is clear.
    case due(CatAskMemory)
    /// The line is on screen. The memory already counts today as asked.
    case asking(CatAskMemory)
  }

  public enum Event: Equatable, Sendable {
    /// Signed in with no partner; `memory` is what was kept, or a new one from today.
    case waiting(CatAskMemory)
    /// Paired or signed out.
    case stoppedWaiting
    case moment(CatAskMoment)
    /// Whether Home is clear of sheets, hints, games and other cards.
    case screen(clear: Bool, day: Int)
    case inviteTapped
    case notNowTapped
  }

  public enum Output: Equatable, Sendable {
    case keep(CatAskMemory)
    case report(CatAskReport)
    /// Starts the invite, as Home's Invite control does.
    case invite
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.off, .waiting(let memory)):
      return (.quiet(memory), [])

    case (.quiet, .stoppedWaiting), (.due, .stoppedWaiting), (.asking, .stoppedWaiting):
      return (.off, [])

    case (.quiet(let memory), .moment(let moment)):
      guard wantsToAsk(memory, at: moment) else { return (state, []) }
      return (.due(memory), [])

    case (.due(let memory), .screen(true, let day)):
      let asked = memory.asked(on: day)
      return (.asking(asked), [.keep(asked), .report(.shown)])

    case (.asking(let memory), .screen(false, _)):
      // Covered by a sheet or a hint: today's ask is spent, but it is not a "Not now".
      return (.quiet(memory), [])

    case (.asking(let memory), .inviteTapped):
      let accepted = memory.accepted()
      return (.quiet(accepted), [.keep(accepted), .report(.action), .invite])

    case (.asking(let memory), .notNowTapped):
      let declined = memory.declined()
      return (.quiet(declined), [.keep(declined), .report(.dismissed)])

    case (.off, .stoppedWaiting), (.off, .moment), (.off, .screen), (.off, .inviteTapped),
      (.off, .notNowTapped),
      (.quiet, .waiting), (.quiet, .screen), (.quiet, .inviteTapped), (.quiet, .notNowTapped),
      (.due, .waiting), (.due, .moment), (.due, .screen(false, _)), (.due, .inviteTapped),
      (.due, .notNowTapped),
      (.asking, .waiting), (.asking, .moment), (.asking, .screen(true, _)):
      return (state, [])
    }
  }

  /// Care asks on any due day; an open asks only on a later day than the first, which onboarding
  /// already spent on the invite page.
  static func wantsToAsk(_ memory: CatAskMemory, at moment: CatAskMoment) -> Bool {
    guard !moment.inviteOut, memory.isDue(on: moment.day) else { return false }
    switch moment.kind {
    case .cared: return true
    case .opened: return moment.day > memory.since
    }
  }
}

/// How the ask is counted: as a hint, `TipShown`, `TipAction` and `TipDismissed` with `CatAsk.hintId`.
public enum CatAskReport: Equatable, Sendable {
  case shown
  case action
  case dismissed
}

public enum CatAsk {
  /// The detail of the hint events, so the admin's hint table lists the ask beside the hints.
  public static let hintId = "invite-cat"
  /// "Not now"s in a row before the cat asks only once a week.
  static let patientAfter = 3
  static let patientGap = 7

  /// Days since 2001-01-01 in `calendar`, so a day starts at the person's midnight.
  public static func day(of date: Date, calendar: Calendar = .current) -> Int {
    let start = calendar.startOfDay(for: date)
    let origin = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
    return calendar.dateComponents([.day], from: origin, to: start).day ?? 0
  }

  /// What the cat says, in its own voice, one line a day in turn. `partner` is `PartnerWords.subject`.
  public static func line(day: Int, partner: String) -> String {
    let lines = [
      String(localized: "I keep looking at the door. Is \(partner) coming?"),
      String(localized: "There's room on my cushion for one more. Can \(partner) come?"),
      String(localized: "I'd love to meet \(partner). Will you invite them?"),
    ]
    let turn = ((day % lines.count) + lines.count) % lines.count
    return lines[turn]
  }
}
