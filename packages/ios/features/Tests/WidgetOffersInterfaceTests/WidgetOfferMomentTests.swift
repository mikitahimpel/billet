import Foundation
import Testing
import Wire

@testable import WidgetOffersInterface

private let utc: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "UTC")!
  return calendar
}()

/// 2026-12-30 18:00 UTC.
private let now = Date(timeIntervalSince1970: 1_798_653_600)
private let hour: TimeInterval = 3600

private func moment(
  paired: Bool = true, widgets: Set<WidgetKindDetail>? = [], news: PartnerArrival? = nil,
  asked: Bool = false, accountStart: Date? = nil, otherOffer: Bool = false
) -> WidgetOfferMoment {
  WidgetOfferMoment(
    paired: paired, widgets: widgets, news: news, asked: asked, accountStart: accountStart,
    otherOffer: otherOffer, now: now, calendar: utc)
}

private let drawing = PartnerArrival(.drawing, at: now.addingTimeInterval(-hour))
private let yesterday = now.addingTimeInterval(-24 * hour)

@Suite struct WidgetOfferMomentTests {
  @Test func freshNewsFromThePartnerOffersTheLockScreen() {
    #expect(moment(news: drawing).pick(done: []) == .partnerNews(.drawing))
    let note = PartnerArrival(.note, at: now.addingTimeInterval(-47 * hour))
    #expect(moment(news: note).pick(done: []) == .partnerNews(.note))
  }

  @Test func newsFromAheadOfThisPhonesClockIsFresh() {
    let ahead = PartnerArrival(.drawing, at: now.addingTimeInterval(60))
    #expect(moment(news: ahead).pick(done: []) == .partnerNews(.drawing))
  }

  @Test func oldNewsIsNotTheMoment() {
    let old = PartnerArrival(.drawing, at: now.addingTimeInterval(-49 * hour))
    #expect(moment(news: old).pick(done: []) == nil)
  }

  @Test func aWidgetThatShowsTheirNewsAlreadyIsEnough() {
    #expect(moment(widgets: [.lockPartner], news: drawing).pick(done: []) == nil)
    #expect(moment(widgets: [.drawing], news: drawing).pick(done: []) == nil)
    #expect(moment(widgets: [.cat], news: drawing).pick(done: []) == .partnerNews(.drawing))
  }

  @Test func eachOfferIsMadeOnce() {
    #expect(moment(news: drawing).pick(done: [.partnerNews]) == nil)
    let asked = moment(asked: true, accountStart: yesterday)
    #expect(asked.pick(done: [.goal]) == nil)
  }

  @Test func theGoalWaitsForTheSecondDay() {
    let today = now.addingTimeInterval(-17 * hour)
    #expect(moment(asked: true, accountStart: today).pick(done: []) == nil)
    let lastNight = now.addingTimeInterval(-19 * hour)
    #expect(moment(asked: true, accountStart: lastNight).pick(done: []) == .goal)
    let lastWeek = now.addingTimeInterval(-7 * 24 * hour)
    #expect(moment(asked: true, accountStart: lastWeek).pick(done: []) == .goal)
  }

  @Test func theGoalIsOnlyForThoseWhoAskedAndHaveNoWidget() {
    #expect(moment(asked: false, accountStart: yesterday).pick(done: []) == nil)
    #expect(moment(widgets: [.cat], asked: true, accountStart: yesterday).pick(done: []) == nil)
    #expect(moment(asked: true, accountStart: nil).pick(done: []) == nil)
  }

  @Test func eitherOfferStandsForTheGoal() {
    let both = moment(news: drawing, asked: true, accountStart: yesterday)
    #expect(both.pick(done: []) == .partnerNews(.drawing))
    #expect(both.pick(done: [.partnerNews]) == nil)
  }

  @Test func nothingIsOfferedUnpairedWithAnotherOfferOrWithoutWidgetKit() {
    #expect(moment(paired: false, news: drawing).pick(done: []) == nil)
    #expect(moment(news: drawing, otherOffer: true).pick(done: []) == nil)
    #expect(moment(widgets: nil, news: drawing).pick(done: []) == nil)
  }
}
