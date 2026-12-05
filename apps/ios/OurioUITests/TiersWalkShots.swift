import XCTest

/// Stills of every tier lists screen and the Us tab, for a person to check by eye at each phone size and text size.
/// Runs only when UISHOTS is set; the stills are attachments of the test result.
final class TiersWalkShots: XCTestCase {
    /// The launch splash covers the screen for a few seconds; the first, cold launch takes longer.
    private static let splash: TimeInterval = 9
    private static let settle: TimeInterval = 1.5
    /// Home opens the sheet once it is up, which takes long on a busy Mac.
    private static let sheetOpens: TimeInterval = 60
    /// The button on each stage's home that opens the screen behind it, and that screen's still.
    private static let inside: [String: (String, String)] = [
        "ranking": ("Rank", "board"),
        "waiting": ("See my list", "my-list"),
        "sideBySide": ("tiersPast-game-1", "side-by-side"),
    ]

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UISHOTS"] == "1", "shots run only when asked for")
    }

    @MainActor
    func testTiersScreens() {
        for stage in ["empty", "ranking", "waiting", "sideBySide"] {
            let app = launch(["-uitestTiers", stage])
            _ = app.buttons["Close"].waitForExistence(timeout: Self.sheetOpens)
            Thread.sleep(forTimeInterval: Self.settle)
            shot("tiers-\(stage)")
            if let (button, name) = Self.inside[stage], app.buttons[button].waitForExistence(timeout: 10) {
                app.buttons[button].tap()
                Thread.sleep(forTimeInterval: Self.settle)
                shot("tiers-\(name)")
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
