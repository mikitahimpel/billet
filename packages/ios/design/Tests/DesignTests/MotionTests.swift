import Testing

@testable import Design

@Suite struct MotionTests {
  @Test func quickIsShorterThanTheStandardOne() {
    #expect(0 < Motion.quick && Motion.quick < Motion.standard)
  }
}
