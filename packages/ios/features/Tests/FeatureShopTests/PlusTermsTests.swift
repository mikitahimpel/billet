import Foundation
import Payments
import Testing
import Wire

@testable import FeatureShop

@Suite struct PlusTermsTests {
  let monthly = PlusOffer(
    id: "com.ourio.app.plus.monthly", plan: .monthly, displayName: "Ourio Plus",
    displayPrice: "$4.99")
  let yearly = PlusOffer(
    id: "com.ourio.app.plus.yearly", plan: .yearly, displayName: "Ourio Plus, yearly",
    displayPrice: "$39.99", trialDays: 7)
  let today = Date(timeIntervalSince1970: 1_795_000_000)
  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }

  @Test func theButtonNamesTheChargeOrTheFreeWeek() {
    #expect(PlusTerms.button(monthly) == "Subscribe for $4.99 a month")
    #expect(PlusTerms.button(yearly) == "Start the free week")
    let used = PlusOffer(
      id: yearly.id, plan: .yearly, displayName: yearly.displayName, displayPrice: "$39.99")
    #expect(PlusTerms.button(used) == "Subscribe for $39.99 a year")
  }

  @Test func theTrialTermsSayWhatIsChargedWhenAndThatTheFirstParcelWaitsForIt() {
    let terms = PlusTerms.terms(yearly, today: today, calendar: calendar)
    let charge = calendar.date(byAdding: .day, value: 7, to: today)!
      .formatted(.dateTime.day().month(.wide))
    #expect(terms.contains("Free for 7 days, then $39.99 a year from \(charge)."))
    #expect(terms.contains("first parcel comes with that payment"))
    #expect(terms.contains("cancel before \(charge) and nothing is charged"))
    #expect(terms.contains("Renews each year until you cancel."))
  }

  @Test func aPlanWithoutATrialSaysOnlyHowItRenews() {
    let terms = PlusTerms.terms(monthly, today: today, calendar: calendar)
    #expect(terms.hasPrefix("Renews each month until you cancel."))
    #expect(!terms.contains("Free"))
  }

  @Test func theCollectionNamesEachColourAndKnowsItsPieces() {
    let pieces = PlusCollection.pieces(cat: "Mochi")
    #expect(pieces.map(\.id) == PlusCatalog.standard.collection.map(\.piece))
    #expect(PlusCollection.name(of: "beanbag-sage", cat: "Mochi") == "Sage bean bag")
    #expect(PlusCollection.name(of: "recordplayer", cat: "Mochi") == "Record player")
    #expect(PlusCollection.name(of: "armchair", cat: "Mochi") == nil)
    #expect(Catalog.name("beanbag-terracotta", cat: "Mochi") == "Terracotta bean bag")
    #expect(Catalog.name("armchair", cat: "Mochi") == "Cloud Armchair")
  }
}
