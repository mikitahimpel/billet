import RecapInterface
import Testing
import Wire

struct RecapMachineTests {
  typealias State = RecapMachine.State
  typealias Event = RecapMachine.Event

  static let week = RecapWeek(first: "2026-12-21", last: "2026-12-27")
  static let counts = RecapCounts(
    drawings: 3, photos: 1, words: 2, games: 4, care: 6, pieces: 0, daysTogether: 5, quizzes: 0)
  static let shown = RecapShownWeek(week: week, counts: counts, insights: .offered)
  static let ready = WeeklyRecapResponse.ready(week: week, counts: counts, insights: .offered)

  static let states: [State] = [
    .idle, .loading(nil), .loading(shown), .closed, .failed, .loaded(shown),
  ]
  static let events: [Event] = [
    .appeared, .loaded(ready), .loaded(.quiet(week: week)), .closed, .loadFailed,
  ]

  @Test func appearingStartsOneLoad() {
    #expect(RecapMachine.transition(.idle, .appeared) == (.loading(nil), [.load]))
    #expect(RecapMachine.transition(.closed, .appeared) == (.loading(nil), [.load]))
    #expect(RecapMachine.transition(.failed, .appeared) == (.loading(nil), [.load]))
    #expect(
      RecapMachine.transition(.loaded(Self.shown), .appeared) == (.loading(Self.shown), [.load]))
  }

  @Test func aReadyWeekIsShown() {
    #expect(
      RecapMachine.transition(.loading(nil), .loaded(Self.ready)) == (.loaded(Self.shown), []))
  }

  @Test func aQuietWeekOrAClosedRecapShowsNoCard() {
    #expect(
      RecapMachine.transition(.loading(Self.shown), .loaded(.quiet(week: Self.week))) == (
        .closed, []
      ))
    #expect(RecapMachine.transition(.loading(Self.shown), .closed) == (.closed, []))
  }

  @Test func aFailedLoadKeepsTheWeekShownOrFails() {
    #expect(RecapMachine.transition(.loading(Self.shown), .loadFailed) == (.loaded(Self.shown), []))
    #expect(RecapMachine.transition(.loading(nil), .loadFailed) == (.failed, []))
  }

  @Test func everyOtherEventIsRejected() {
    let accepted: Set<String> = [
      "idle/appeared", "closed/appeared", "failed/appeared", "loaded/appeared",
      "loading/loaded", "loading/closed", "loading/loadFailed",
    ]
    for state in Self.states {
      for event in Self.events where !accepted.contains("\(Self.name(state))/\(Self.name(event))") {
        let (next, outputs) = RecapMachine.transition(state, event)
        #expect(next == state, "\(state) on \(event)")
        #expect(outputs.isEmpty, "\(state) on \(event)")
      }
    }
  }

  static func name(_ state: State) -> String {
    switch state {
    case .idle: "idle"
    case .loading: "loading"
    case .closed: "closed"
    case .failed: "failed"
    case .loaded: "loaded"
    }
  }

  static func name(_ event: Event) -> String {
    switch event {
    case .appeared: "appeared"
    case .loaded: "loaded"
    case .closed: "closed"
    case .loadFailed: "loadFailed"
    }
  }
}
