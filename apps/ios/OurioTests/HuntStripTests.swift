import FeatureMischief
import Foundation
import MischiefInterface
import ProfileInterface
import Testing
@testable import Billet

@Suite struct HuntStripTests {
    private let hide = MischiefHide(id: "h", by: "leo", spot: .basket, line: nil, at: .now, found: nil)

    private func hunt(_ looks: [(MischiefSpot, Warmth)]) -> MischiefHuntMachine.Hunt {
        var state = MischiefHuntMachine.State.hunting(.init(hide: hide, startedAt: .now))
        for (spot, warmth) in looks { state = MischiefHuntMachine.transition(state, .look(spot, warmth: warmth, at: .now)).0 }
        guard case .hunting(let hunt) = state else { fatalError("not hunting") }
        return hunt
    }

    @Test func beforeALookItAsksForATap() {
        #expect(HuntStrip.words(hunt([])) == "Tap a spot to look there.")
    }

    @Test(arguments: [
        (Warmth.cold, "Cold. Nowhere near."), (.cool, "Cool. Not far off."),
        (.warm, "Warm! Close by."), (.hot, "Hot! Right next to it."),
    ])
    func eachLookGetsItsLine(warmth: Warmth, line: String) {
        #expect(HuntStrip.words(hunt([(.sill, warmth)])) == line)
    }

    @Test func afterThreeMissesTheTailShows() {
        let looks: [(MischiefSpot, Warmth)] = [(.sill, .cold), (.tree, .cold), (.crate, .cool)]
        #expect(HuntStrip.words(hunt(looks)) == "Its tail is sticking out. Can you spot it?")
    }

    @Test func theClueIsTheHidersLine() {
        let withLine = MischiefHide(id: "h", by: "leo", spot: .slippers, line: "cosy toes", at: .now, found: nil)
        #expect(HuntStrip.clue(withLine, partner: PartnerWords(name: "Leo")) == "Leo's clue: “cosy toes”")
        #expect(HuntStrip.clue(withLine, partner: PartnerWords(name: nil)) == "Your partner's clue: “cosy toes”")
    }

    @Test func withoutALineTheClueNamesTheRoom() {
        let bare = MischiefHide(id: "h", by: "leo", spot: .slippers, line: nil, at: .now, found: nil)
        #expect(HuntStrip.clue(bare, partner: PartnerWords(name: "Leo")) == "Leo hid the mouse in the Bedroom.")
        #expect(HuntStrip.clue(bare, partner: PartnerWords(name: nil)) == "Your partner hid the mouse in the Bedroom.")
    }
}
