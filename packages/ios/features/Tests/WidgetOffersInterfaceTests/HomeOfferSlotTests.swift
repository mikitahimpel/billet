import Testing

@testable import WidgetOffersInterface

@Suite struct HomeOfferSlotTests {
  @Test func theFirstOfferInAnOpenHasItAndTheOtherWaits() {
    var slot = HomeOfferSlot()
    let primer = slot.claim(.notifications)
    let widget = slot.claim(.widget)
    let primerAgain = slot.claim(.notifications)
    #expect(primer)
    #expect(!widget)
    #expect(primerAgain)
    #expect(slot.isHeld(byOtherThan: .widget))
    #expect(!slot.isHeld(byOtherThan: .notifications))
  }

  @Test func leavingTheAppFreesIt() {
    var slot = HomeOfferSlot()
    let widget = slot.claim(.widget)
    slot.free()
    #expect(widget)
    #expect(!slot.isHeld(byOtherThan: .notifications))
    let primer = slot.claim(.notifications)
    #expect(primer)
  }
}
