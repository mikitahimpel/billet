import Foundation
import Testing

@testable import StoryInterface

@Suite struct SeasonProgressTests {
  let casebook = EpisodeCatalog.casebook!
  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }
  let day0 = Date(timeIntervalSince1970: Double(1_799_971_200 + 10 * 3600))

  func at(_ days: Int, hours: Int = 0) -> Date {
    day0.addingTimeInterval(Double(days * 86_400 + hours * 3600))
  }

  /// Every beat of `episode` found on `day`, and a name.
  func solved(_ episode: Int, day: Int, name: String? = nil) -> [CaseMark] {
    let data = casebook.episodes[episode]
    let beats = data.beats.map {
      CaseMark(episode: data.id, kind: .found, ref: $0.id, at: at(day))
    }
    let named = CaseMark(
      episode: data.id, kind: .named, ref: name ?? data.culprit, at: at(day, hours: 1))
    return beats + [named]
  }

  func told(_ episode: Int, day: Int) -> CaseMark {
    CaseMark(
      episode: casebook.episodes[episode].id, kind: .found, ref: Episode.endingRef,
      at: at(day, hours: 2))
  }

  func season(mine: [CaseMark] = [], partner: [CaseMark] = [], now: Date) -> SeasonProgress {
    SeasonProgress(casebook: casebook, mine: mine, partner: partner, now: now, calendar: calendar)
  }

  @Test func aFreshPairStartsOnTheFirstCase() {
    let state = season(now: at(0))
    #expect(state.chapter == .playing(0))
    #expect(state.focus == 0)
    #expect(state.told.isEmpty)
    #expect(state.latestSouvenir == nil)
  }

  @Test func theEndingWaitsOnThisPhoneBeforeAnythingElse() {
    let state = season(mine: solved(0, day: 0), partner: solved(0, day: 0), now: at(3))
    #expect(state.chapter == .playing(0))
    #expect(state.cases[0].stage == .readyToTell(verdict: .both))
  }

  @Test func theNextCaseOpensTheDayAfterBothNamed() {
    let mine = solved(0, day: 0) + [told(0, day: 0)]
    let partner = solved(0, day: 0)
    let sameDay = season(mine: mine, partner: partner, now: at(0, hours: 5))
    #expect(sameDay.chapter == .between(finished: 0, opensOn: calendar.startOfDay(for: at(1))))
    #expect(sameDay.focus == 0)
    #expect(sameDay.told == [0])
    #expect(sameDay.latestSouvenir?.id == "shiny-button")
    #expect(season(mine: mine, partner: partner, now: at(1)).chapter == .playing(1))
    #expect(season(mine: mine, partner: partner, now: at(300)).chapter == .playing(1))
  }

  @Test func theLaterNameSetsThePace() {
    let mine = solved(0, day: 0) + [told(0, day: 6)]
    let partner = solved(0, day: 5)
    let state = season(mine: mine, partner: partner, now: at(5, hours: 10))
    #expect(state.chapter == .between(finished: 0, opensOn: calendar.startOfDay(for: at(6))))
  }

  @Test func aCaseThePartnerStartedIsOpenHereToo() {
    let next = casebook.episodes[1]
    let started = CaseMark(
      episode: next.id, kind: .found, ref: next.beats[0].id, at: at(0, hours: 3))
    let mine = solved(0, day: 0) + [told(0, day: 0)]
    let state = season(mine: mine, partner: solved(0, day: 0) + [started], now: at(0, hours: 4))
    #expect(state.chapter == .playing(1))
  }

  @Test func everyEndingHeardIsTheFinale() {
    var mine: [CaseMark] = []
    var partner: [CaseMark] = []
    for index in casebook.episodes.indices {
      mine += solved(index, day: index * 7) + [told(index, day: index * 7)]
      partner += solved(index, day: index * 7)
    }
    let state = season(mine: mine, partner: partner, now: at(60))
    #expect(state.chapter == .finale)
    #expect(state.focus == nil)
    #expect(state.told == Array(casebook.episodes.indices))
    #expect(state.latestSouvenir?.id == casebook.episodes.last?.souvenir.id)
  }

  @Test func aPartnerWhoHasNotHeardTheEndingDoesNotHoldTheOtherBack() {
    let mine = solved(0, day: 0) + [told(0, day: 0)]
    let partner = solved(0, day: 0)
    let theirs = season(mine: partner, partner: mine, now: at(2))
    #expect(theirs.chapter == .playing(0))
    #expect(season(mine: mine, partner: partner, now: at(2)).chapter == .playing(1))
  }
}
