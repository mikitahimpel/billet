import SwiftUI
import Testing
@testable import Billet

@Suite struct DecorPanelTests {
    @Test func theClosetIsFourSmallColumnsThreeAtTheLargestStandardSizesAndOneAtTheAccessibilitySizes() {
        #expect(DecorPanel.closetColumns(at: .large) == 4)
        #expect(DecorPanel.closetColumns(at: .xLarge) == 4)
        #expect(DecorPanel.closetColumns(at: .xxLarge) == 3)
        #expect(DecorPanel.closetColumns(at: .xxxLarge) == 3)
        #expect(DecorPanel.closetColumns(at: .accessibility1) == 1)
        #expect(DecorPanel.closetColumns(at: .accessibility5) == 1)
    }
}
