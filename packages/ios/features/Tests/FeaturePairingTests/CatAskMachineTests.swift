import Foundation
import Testing

@testable import FeaturePairing

typealias Ask = CatAskMachine

private let fresh = CatAskMemory(since: 100)
private let askedYesterday = CatAskMemory(since: 100, lastAsked: 101)

private func cared(_ day: Int, inviteOut: Bool = false) -> Ask.Event {
  .moment(CatAskMoment(.cared, day: day, inviteOut: inviteOut))
}

private func opened(_ day: Int, inviteOut: Bool = false) -> Ask.Event {
  .moment(CatAskMoment(.opened, day: day, inviteOut: inviteOut))
}

struct CatAskMachineTests {
  @Test func homeWithoutAPartnerWaitsQuietly() {
    let (state, outputs) = Ask.transition(.off, .waiting(fresh))
    #expect(state == .quiet(fresh))
    #expect(outputs.isEmpty)
  }

  @Test func theFirstCareOfTheFirstDayAsksOnceTheScreenIsClear() {
    var (state, outputs) = Ask.transition(.quiet(fresh), cared(100))
    #expect(state == .due(fresh))
    #expect(outputs.isEmpty)
    (state, outputs) = Ask.transition(state, .screen(clear: true, day: 100))
    let asked = CatAskMemory(since: 100, lastAsked: 100)
    #expect(state == .asking(asked))
    #expect(outputs == [.keep(asked), .report(.shown)])
  }

  @Test func theFirstDaysOpenLeavesTheAskToCare() {
    let (state, outputs) = Ask.transition(.quiet(fresh), opened(100))
    #expect(state == .quiet(fresh))
    #expect(outputs.isEmpty)
  }

  @Test func aLaterDaysOpenAsks() {
    let (state, _) = Ask.transition(.quiet(fresh), opened(101))
    #expect(state == .due(fresh))
  }

  @Test(arguments: [cared(101), opened(101)])
  func theCatAsksAtMostOnceADay(event: Ask.Event) {
    let (state, outputs) = Ask.transition(.quiet(askedYesterday), event)
    #expect(state == .quiet(askedYesterday))
    #expect(outputs.isEmpty)
    #expect(Ask.transition(.quiet(askedYesterday), cared(102)).0 == .due(askedYesterday))
  }

  @Test func anInviteThatIsOutKeepsTheCatWaitingInstead() {
    let (state, _) = Ask.transition(.quiet(fresh), cared(100, inviteOut: true))
    #expect(state == .quiet(fresh))
  }

  @Test func inviteFromTheLineStartsTheInviteAndForgetsTheNotNows() {
    let asking = CatAskMemory(since: 100, lastAsked: 104, declines: 2)
    let (state, outputs) = Ask.transition(.asking(asking), .inviteTapped)
    let accepted = CatAskMemory(since: 100, lastAsked: 104, declines: 0)
    #expect(state == .quiet(accepted))
    #expect(outputs == [.keep(accepted), .report(.action), .invite])
  }

  @Test func notNowIsCountedAndRemembered() {
    let asking = CatAskMemory(since: 100, lastAsked: 101)
    let (state, outputs) = Ask.transition(.asking(asking), .notNowTapped)
    let declined = CatAskMemory(since: 100, lastAsked: 101, declines: 1)
    #expect(state == .quiet(declined))
    #expect(outputs == [.keep(declined), .report(.dismissed)])
  }

  @Test func afterThreeNotNowsTheCatAsksOnceAWeek() {
    let patient = CatAskMemory(since: 100, lastAsked: 110, declines: 3)
    #expect(Ask.transition(.quiet(patient), cared(116)).0 == .quiet(patient))
    #expect(Ask.transition(.quiet(patient), cared(117)).0 == .due(patient))
  }

  @Test func aSheetOverTheLineEndsTodaysAskWithoutANotNow() {
    let asked = CatAskMemory(since: 100, lastAsked: 100)
    let (state, outputs) = Ask.transition(.asking(asked), .screen(clear: false, day: 100))
    #expect(state == .quiet(asked))
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [Ask.State.quiet(fresh), .due(fresh), .asking(fresh)])
  func pairingTurnsTheAskOff(state: Ask.State) {
    let (next, outputs) = Ask.transition(state, .stoppedWaiting)
    #expect(next == .off)
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [
    (Ask.State.off, Ask.Event.stoppedWaiting), (.off, cared(100)),
    (.off, .screen(clear: true, day: 100)),
    (.off, .inviteTapped), (.off, .notNowTapped),
    (.quiet(fresh), .waiting(askedYesterday)), (.quiet(fresh), .screen(clear: true, day: 100)),
    (.quiet(fresh), .inviteTapped), (.quiet(fresh), .notNowTapped),
    (.due(fresh), .waiting(askedYesterday)), (.due(fresh), cared(101)),
    (.due(fresh), .screen(clear: false, day: 100)), (.due(fresh), .inviteTapped),
    (.due(fresh), .notNowTapped),
    (.asking(fresh), .waiting(askedYesterday)), (.asking(fresh), cared(101)),
    (.asking(fresh), .screen(clear: true, day: 100)),
  ])
  func rejectedEventsChangeNothing(state: Ask.State, event: Ask.Event) {
    let (next, outputs) = Ask.transition(state, event)
    #expect(next == state)
    #expect(outputs.isEmpty)
  }

  @Test func eachDayHasItsLineAndNamesThePartner() {
    let lines = (0..<3).map { CatAsk.line(day: $0, partner: "Ilya") }
    #expect(Set(lines).count == 3)
    #expect(lines.allSatisfy { $0.contains("Ilya") })
    #expect(CatAsk.line(day: 3, partner: "Ilya") == lines[0])
    #expect(CatAsk.line(day: -1, partner: "Ilya") == lines[2])
  }

  @Test func daysFollowThePhonesMidnight() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    let evening = Date(timeIntervalSince1970: 1_766_437_200)  // 2025-12-22 22:00 Paris
    let pastMidnight = evening.addingTimeInterval(3 * 3600)
    let next = CatAsk.day(of: pastMidnight, calendar: calendar)
    #expect(next == CatAsk.day(of: evening, calendar: calendar) + 1)
  }
}

typealias Send = InviteSendMachine

struct InviteSendMachineTests {
  @Test func anInviteThatIsOutGoesStraightToTheShareSheet() {
    let (state, outputs) = Send.transition(.idle, .tapped(.out(code: "K7QM4R2XHP")))
    #expect(state == .idle)
    #expect(outputs == [.share(code: "K7QM4R2XHP")])
  }

  @Test(arguments: [false, true])
  func withoutAnInviteACodeIsMadeThenShared(failedBefore: Bool) {
    var (state, outputs) = Send.transition(.idle, .tapped(.none(failed: failedBefore)))
    #expect(state == .gettingCode)
    #expect(outputs == [.createInvite])
    (state, outputs) = Send.transition(state, .pairingChanged(.busy))
    #expect(state == .gettingCode)
    #expect(outputs.isEmpty)
    (state, outputs) = Send.transition(state, .pairingChanged(.out(code: "K7QM4R2XHP")))
    #expect(state == .idle)
    #expect(outputs == [.share(code: "K7QM4R2XHP")])
  }

  @Test func aCodeAlreadyOnItsWayIsWaitedFor() {
    let (state, outputs) = Send.transition(.idle, .tapped(.busy))
    #expect(state == .gettingCode)
    #expect(outputs.isEmpty)
  }

  @Test func aCodeThatCantBeMadeOpensThePairingSheet() {
    let (state, outputs) = Send.transition(.gettingCode, .pairingChanged(.none(failed: true)))
    #expect(state == .idle)
    #expect(outputs == [.openPairing])
  }

  @Test(arguments: [InviteStatus.none(failed: false), .paired])
  func aCancelledOrFinishedPairingStopsWaiting(status: InviteStatus) {
    let (state, outputs) = Send.transition(.gettingCode, .pairingChanged(status))
    #expect(state == .idle)
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [
    (Send.State.idle, Send.Event.tapped(.paired)),
    (.idle, .pairingChanged(.out(code: "K7QM4R2XHP"))),
    (.idle, .pairingChanged(.none(failed: true))), (.gettingCode, .tapped(.none(failed: false))),
    (.gettingCode, .tapped(.out(code: "K7QM4R2XHP"))),
  ])
  func rejectedEventsChangeNothing(state: Send.State, event: Send.Event) {
    let (next, outputs) = Send.transition(state, event)
    #expect(next == state)
    #expect(outputs.isEmpty)
  }

  @Test func anInviteThatRanOutIsNoInvite() {
    let waiting = PairingMachine.State.waiting(
      code: "K7QM4R2XHP", expiresAt: 1_000, request: 1, misses: 0)
    #expect(InviteStatus(waiting, now: 999) == .out(code: "K7QM4R2XHP"))
    #expect(InviteStatus(waiting, now: 1_000) == .none(failed: false))
    #expect(
      InviteStatus(.choosing(failure: .unavailable, request: 1), now: 0) == .none(failed: true))
  }
}

struct InviteReminderTests {
  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
  }

  private func date(_ day: Int, _ hour: Int) -> Date {
    let components = DateComponents(year: 2026, month: 12, day: day, hour: hour)
    return calendar.date(from: components)!
  }

  @Test func remindersComeOnTheFirstThirdAndSeventhEvenings() {
    let since = CatAsk.day(of: date(1, 10), calendar: calendar)
    #expect(InviteReminder.next(since: since, now: date(1, 10), calendar: calendar) == date(2, 19))
    #expect(InviteReminder.next(since: since, now: date(2, 18), calendar: calendar) == date(2, 19))
    #expect(InviteReminder.next(since: since, now: date(2, 20), calendar: calendar) == date(4, 19))
    #expect(InviteReminder.next(since: since, now: date(5, 9), calendar: calendar) == date(8, 19))
  }

  @Test func noReminderAfterTheSeventhEvening() {
    let since = CatAsk.day(of: date(1, 10), calendar: calendar)
    #expect(InviteReminder.next(since: since, now: date(8, 19), calendar: calendar) == nil)
    #expect(InviteReminder.next(since: since, now: date(20, 9), calendar: calendar) == nil)
  }
}
