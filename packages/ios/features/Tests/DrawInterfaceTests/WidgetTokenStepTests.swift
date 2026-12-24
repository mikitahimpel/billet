import Testing

@testable import DrawInterface

@Suite struct WidgetTokenStepTests {
  @Test func aPlacedWidgetsNewTokenIsRegistered() {
    #expect(WidgetTokenStep.next(placed: true, token: "a", registered: nil) == .register("a"))
    #expect(WidgetTokenStep.next(placed: true, token: "b", registered: "a") == .register("b"))
  }

  @Test func aTokenTheServerHasIsLeft() {
    #expect(WidgetTokenStep.next(placed: true, token: "a", registered: "a") == .nothing)
    #expect(WidgetTokenStep.next(placed: true, token: nil, registered: nil) == .nothing)
  }

  @Test func theTokenIsTakenBackOnceNoWidgetIsPlaced() {
    #expect(WidgetTokenStep.next(placed: false, token: "a", registered: "a") == .forget)
    #expect(WidgetTokenStep.next(placed: false, token: "a", registered: nil) == .nothing)
  }
}
