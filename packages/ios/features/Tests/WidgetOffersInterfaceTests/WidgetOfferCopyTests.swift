import ProfileInterface
import Testing

@testable import WidgetOffersInterface

@Suite struct WidgetOfferCopyTests {
  @Test func thePartnersOfferNamesThemAndTheWidgetToPick() {
    let copy = WidgetOfferCopy(.partnerNews(.drawing), partner: PartnerWords(name: "Ilya"))
    #expect(copy.title == "Put Ilya's drawings on your Lock Screen")
    #expect(copy.steps.contains("Find Ourio and tap Drawing."))
    #expect(copy.sheetTitle == "On your Lock Screen")
  }

  @Test func aNoteOfferPointsAtTheNoteWidget() {
    let copy = WidgetOfferCopy(.partnerNews(.note), partner: PartnerWords(name: nil))
    #expect(copy.title == "Put your partner's notes on your Lock Screen")
    #expect(copy.steps.contains("Find Ourio and tap Note."))
  }

  @Test func theGoalOfferIsForTheHomeScreen() {
    let copy = WidgetOfferCopy(.goal, partner: PartnerWords(name: "Ilya"))
    #expect(copy.sheetTitle == "On your Home Screen")
    #expect(copy.steps.contains("Search for Ourio and choose Mochi."))
    #expect(!copy.text.contains("she") && !copy.text.contains("her "))
  }
}
