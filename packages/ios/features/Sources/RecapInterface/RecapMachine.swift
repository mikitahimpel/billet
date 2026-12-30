import BilletKit
import Foundation
import Wire

/// A week the card can show: what was counted, and what Plus adds.
public struct RecapShownWeek: Equatable, Sendable {
  public let week: RecapWeek
  public let counts: RecapCounts
  public let insights: RecapInsights

  public init(week: RecapWeek, counts: RecapCounts, insights: RecapInsights) {
    self.week = week
    self.counts = counts
    self.insights = insights
  }
}

/// The weekly recap on the Us tab (docs/weekly-recap.md). The server decides whether it shows at
/// all: a 404 or a quiet week keeps it `closed`, and nothing of it is drawn.
public enum RecapMachine: Machine {
  public enum State: Equatable, Sendable {
    /// Not asked yet.
    case idle
    /// Reading the week; the week shown before stays shown meanwhile.
    case loading(RecapShownWeek?)
    /// No card: the server keeps the recap closed, or the week was quiet.
    case closed
    /// The last load failed with nothing to show; the card offers to try again.
    case failed
    case loaded(RecapShownWeek)

    public static let initial = State.idle

    public var shown: RecapShownWeek? {
      switch self {
      case .loaded(let week): week
      case .loading(let week): week
      case .idle, .closed, .failed: nil
      }
    }
  }

  public enum Event: Equatable, Sendable {
    /// The Us tab came up, or Plus may have changed: read the week again.
    case appeared
    case loaded(WeeklyRecapResponse)
    /// The server keeps the recap closed to this phone.
    case closed
    case loadFailed
  }

  public enum Output: Equatable, Sendable {
    case load
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .idle, .closed, .failed:
      switch event {
      case .appeared: return (.loading(nil), [.load])
      // Rejected: no load is out.
      case .loaded, .closed, .loadFailed: return unchanged
      }

    case .loading(let shown):
      switch event {
      case .loaded(.ready(let week, let counts, let insights)):
        return (.loaded(RecapShownWeek(week: week, counts: counts, insights: insights)), [])
      case .loaded(.quiet), .closed: return (.closed, [])
      case .loadFailed:
        guard let shown else { return (.failed, []) }
        return (.loaded(shown), [])
      // Rejected: one load at a time.
      case .appeared: return unchanged
      }

    case .loaded(let shown):
      switch event {
      case .appeared: return (.loading(shown), [.load])
      // Rejected: no load is out.
      case .loaded, .closed, .loadFailed: return unchanged
      }
    }
  }
}
