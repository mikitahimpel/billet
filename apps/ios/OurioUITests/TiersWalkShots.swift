import XCTest

/// Stills of every tier lists screen and the Us tab, for a person to check by eye at each phone size and text size.
/// Runs only when UISHOTS is set; the stills are attachments of the test result.
final class TiersWalkShots: XCTestCase {
    /// The launch splash covers the screen for a few seconds; the first, cold launch takes longer.
    private static let splash: TimeInterval = 9
    private static let settle: TimeInterval = 1.5

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UISHOTS"] == "1", "shots run only when asked for")
    }

    @MainActor
    func testTiersScreens() {
        for stage in ["empty", "ranking", "waiting", "sideBySide"] {
            let app = launch(["-uitestTiers", stage])
            shot("tiers-\(stage)")
            if stage == "ranking", app.buttons["Rank"].waitForExistence(timeout: 10) {
                app.buttons["Rank"].tap()
                Thread.sleep(forTimeInterval: Self.settle)
                shot("tiers-board")
            }
            app.swipeUp()
            Thread.sleep(forTimeInterval: Self.settle)
            shot("tiers-\(stage)-up")
            app.terminate()
        }
    }

    @MainActor
    func testUsTab() {
        let app = launch(["-landingGo", "us"])
        shot("us")
        app.swipeUp()
        Thread.sleep(forTimeInterval: Self.settle)
        shot("us-up")
        app.terminate()
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
        ]
        app.launchArguments += arguments
        if let size = ProcessInfo.processInfo.environment["UISHOTS_TEXT"] {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launch()
        Thread.sleep(forTimeInterval: Self.splash)
        return app
    }

    @MainActor
    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
