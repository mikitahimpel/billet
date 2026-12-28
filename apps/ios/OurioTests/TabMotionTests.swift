import CoreGraphics
import Testing
@testable import Billet

/// The selection pill sits at a tab's slot and a touch picks the tab under it, both in the bar's order.
struct TabMotionTests {
    @Test func theBarRunsWorldMomentsShopUs() {
        #expect(HomeTab.allCases == [.world, .moments, .shop, .us])
        #expect(HomeTab.allCases.map(\.order) == [0, 1, 2, 3])
    }

    @Test(arguments: [
        (CGFloat(0), HomeTab.world),
        (99, .world),
        (100, .moments),
        (250, .shop),
        (399, .us),
    ])
    func aTouchPicksTheTabUnderIt(x: CGFloat, tab: HomeTab) {
        #expect(HomeTab.at(x, across: 400) == tab)
    }

    @Test func pastTheEndsIsTheFirstOrLastTab() {
        #expect(HomeTab.at(-30, across: 400) == .world)
        #expect(HomeTab.at(430, across: 400) == .us)
    }

    @Test(arguments: HomeTab.allCases)
    func theMiddleOfATabsSlotIsThatTab(tab: HomeTab) {
        let slot: CGFloat = 100
        #expect(HomeTab.at(slot * (CGFloat(tab.order) + 0.5), across: 400) == tab)
    }

    @Test func noWidthNoTab() {
        #expect(HomeTab.at(10, across: 0) == nil)
    }
}

/// The lens under the finger: 1:1 across the bar, on a rubber band past its ends, settling on the nearest tab.
struct TabLensTests {
    @Test(arguments: HomeTab.allCases)
    func thePillRestsInTheMiddleOfItsSlot(tab: HomeTab) {
        #expect(tab.barCenter == (Double(tab.order) + 0.5) / 4)
        #expect(HomeTab.at(tab.barCenter, across: 1) == tab)
    }

    @Test(arguments: [0.125, 0.2, 0.5, 0.61, 0.875])
    func betweenTheEndSlotsTheLensIsUnderTheFinger(finger: Double) {
        #expect(TabLens(finger: finger).center == finger)
    }

    @Test(arguments: [(0.1, HomeTab.world), (0.26, .moments), (0.49, .moments), (0.51, .shop), (0.8, .us)])
    func theLensSettlesOnTheTabUnderIt(finger: Double, tab: HomeTab) {
        #expect(TabLens(finger: finger).tab == tab)
    }

    @Test func pastTheEndsTheLensLagsAndNeverLeavesTheBar() {
        let end = TabLens.end
        let reach = TabLens.reach
        let fingers = [0.1, 0, -0.2, -1, -10]
        let centers = fingers.map { TabLens(finger: $0).center }
        // Each finger further out moves the lens less far out, and never past `reach` beyond the end slot's middle.
        #expect(zip(centers, centers.dropFirst()).allSatisfy { $0 > $1 })
        #expect(zip(fingers, centers).allSatisfy { finger, center in center > finger })
        #expect(centers.allSatisfy { $0 > end - reach })
        #expect(TabLens(finger: 100).center < 1 - end + reach)
        #expect(TabLens(finger: 1).center > 1 - end)
    }

    @Test func pastTheEndsTheLensStillSettlesOnTheEndTab() {
        #expect(TabLens(finger: -3).tab == .world)
        #expect(TabLens(finger: 4).tab == .us)
    }
}

/// The finger on the bar: every state against every event, the rejected pairs included.
struct TabBarMachineTests {
    typealias Machine = TabBarMachine

    @Test(arguments: [0.1, 0.4, 0.9])
    func aPressRaisesTheLensUnderTheFinger(finger: Double) {
        #expect(Machine.transition(.idle, .pressed(finger: finger)) == (.held(TabLens(finger: finger)), []))
    }

    @Test(arguments: [-0.3, 0.3, 0.7, 1.4])
    func aSlideCarriesTheLens(finger: Double) {
        let held = Machine.State.held(TabLens(finger: 0.5))
        #expect(Machine.transition(held, .moved(finger: finger)) == (.held(TabLens(finger: finger)), []))
    }

    @Test func aSecondFingerTakesTheLens() {
        let held = Machine.State.held(TabLens(finger: 0.2))
        #expect(Machine.transition(held, .pressed(finger: 0.8)) == (.held(TabLens(finger: 0.8)), []))
    }

    @Test func liftingLowersTheLens() {
        #expect(Machine.transition(.held(TabLens(finger: 0.6)), .lifted) == (.idle, []))
    }

    @Test func aMoveAfterTheLiftChangesNothing() {
        #expect(Machine.transition(.idle, .moved(finger: 0.4)) == (.idle, []))
    }

    @Test func aSecondLiftChangesNothing() {
        #expect(Machine.transition(.idle, .lifted) == (.idle, []))
    }

    @Test func onlyAHeldBarHasALens() {
        #expect(Machine.State.idle.lens == nil)
        #expect(Machine.State.held(TabLens(finger: 0.3)).lens == TabLens(finger: 0.3))
    }
}
