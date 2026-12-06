import XCTest

/// The tier lists board fits between the sheet's bar and its "Done" with nothing to scroll, at the phone's own text size
/// and the largest: a scroll would take a card's drag for itself, and a board past the edge hides "Done".
final class TiersBoardFitTests: XCTestCase {
    @MainActor
    func testTheBoardFitsAtTheRegularTextSize() {
        assertFits(textSize: nil)
    }

    @MainActor
    func testTheBoardFitsAtTheLargestTextSize() {
        assertFits(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    private func assertFits(textSize: String?) {
        let app = XCUIApplication()
        app.launchArguments += [
            "-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
            "-uitestTiers", "ranking",
        ]
        if let textSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize]
        }
        app.launch()

        let top = app.otherElements["tiersLane-s"]
        let tray = app.otherElements["tiersTray"]
        let done = app.buttons["tiersRankDone"]
        // The bar's title and its count read as one header.
        let title = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "🍽️ Dinners")).firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 60), "the board did not open")
        XCTAssertTrue(title.exists, "the bar does not name the theme")
        XCTAssertTrue(done.exists, "the sheet has no Done")

        let screen = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(title.frame.maxY, top.frame.minY, "the top lane runs under the bar's title")
        XCTAssertLessThanOrEqual(tray.frame.maxY, done.frame.minY, "the tray runs under Done")
        XCTAssertTrue(screen.contains(done.frame), "Done is off the screen: \(done.frame) in \(screen)")
        XCTAssertTrue(screen.contains(title.frame), "the title is off the screen: \(title.frame) in \(screen)")
        XCTAssertTrue(done.isHittable, "Done is covered")
    }
}
