import Testing

@testable import Design

@Suite struct TileButtonTests {
  @Test func onlyPlacingIsAButtonOnceOwned() {
    #expect(TileButton.Face.place.chrome == .raised)
    #expect(TileButton.Face.inRoom.chrome == .label)
  }

  @Test func eachFaceHasItsChrome() {
    #expect(TileButton.Face.price(90, was: 120).chrome == .honey)
    #expect(TileButton.Face.price(90, was: nil).chrome == .honey)
    #expect(TileButton.Face.short(missing: 40, price: 140).chrome == .raised)
    #expect(TileButton.Face.owned.chrome == .label)
  }
}
