import XCTest

/// Stills of the weekly recap: the Us tab without it and with it, and its sheet with Plus and without. Runs only when
/// UISHOTS is set; the stills are attachments of the test result.
final class RecapWalkShots: XCTestCase {
    /// The launch splash covers the screen for a few seconds; the first, cold launch takes longer.
    private static let splash: TimeInterval = 9
    private static let settle: TimeInterval = 1.5
    private static let appears: TimeInterval = 60

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UISHOTS"] == "1", "shots run only when asked for")
    }

    @MainActor
    func testRecapScreens() {
        let before = launch(stage: "none")
        openUs(before)
        shot("us-without-recap")
        before.terminate()

        for stage in ["active", "offered"] {
            let app = launch(stage: stage)
            openUs(app)
            let card = app.buttons["recapCard"]
            guard card.waitForExistence(timeout: Self.appears) else {
                XCTFail("no recap card for \(stage)")
                return
            }
            Thread.sleep(forTimeInterval: Self.settle)
            shot("us-with-recap-\(stage)")
            card.tap()
            Thread.sleep(forTimeInterval: Self.settle * 2)
            shot("recap-sheet-\(stage)")
            app.swipeUp()
            Thread.sleep(forTimeInterval: Self.settle)
            shot("recap-sheet-\(stage)-up")
            app.terminate()
        }
    }

    @MainActor
    private func openUs(_ app: XCUIApplication) {
        let tab = app.buttons["Us"].firstMatch
        if tab.waitForExistence(timeout: Self.appears) { tab.tap() }
        Thread.sleep(forTimeInterval: Self.settle * 2)
    }

    @MainActor
    private func launch(stage: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
            "-uitestUs", "paired", "-uitestRecap", stage,
        ]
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
