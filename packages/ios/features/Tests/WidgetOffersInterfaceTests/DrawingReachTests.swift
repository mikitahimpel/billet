import ProfileInterface
import Testing

@testable import WidgetOffersInterface

@Suite struct DrawingReachTests {
  private let ilya = PartnerWords(name: "Ilya")

  @Test(arguments: [
    (true as Bool?, DrawingReach.lockScreen), (false, .app), (nil, .unknown),
  ])
  func theServersAnswerIsTheReach(answer: Bool?, reach: DrawingReach) {
    #expect(DrawingReach(partnerHasDrawingWidget: answer) == reach)
  }

  @Test func eachReachSaysWhereTheDrawingGoes() {
    #expect(DrawingReach.lockScreen.line(partner: ilya) == "Lands on Ilya's Lock Screen")
    #expect(
      DrawingReach.app.line(partner: ilya) == "Ilya sees it in the app: no Lock Screen widget yet")
    #expect(
      DrawingReach.unknown.line(partner: PartnerWords(name: nil))
        == "Shows on your partner's Lock Screen if they have the widget")
  }

  @Test func theMenuNamesThePartner() {
    #expect(DrawingReach.menuTitle(partner: ilya) == "Draw on Ilya's Lock Screen")
  }
}
