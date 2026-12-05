import XCTest

/// Stills of every tier lists screen and the Us tab, for a person to check by eye at each phone size and text size.
/// Runs only when UISHOTS is set; the stills are attachments of the test result.
final class TiersWalkShots: XCTestCase {
    /// The launch splash covers the screen for a few seconds; the first, cold launch takes longer.
    private static let splash: TimeInterval = 9
    private static let settle: TimeInterval = 1.5
    /// Home opens the sheet once it is up, which takes long on a busy Mac.
    private static let sheetOpens: TimeInterval = 60
    /// The button on a stage's first page that opens the screen behind it, and that screen's still. A game still
    /// being ranked opens on the board or the waiting page itself.
    private static let inside: [String: (String, String)] = [
        "sideBySide": ("tiersPast-game-1", "side-by-side")
    ]
    private static let scrolls = 4

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UISHOTS"] == "1", "shots run only when asked for")
    }

    @MainActor
    func testTiersScreens() {
        for stage in ["empty", "ranking", "waiting", "sideBySide"] {
            let app = launch(["-uitestTiers", stage])
            _ = app.buttons["Close"].firstMatch.waitForExistence(timeout: Self.sheetOpens)
            Thread.sleep(forTimeInterval: Self.settle)
            shot("tiers-\(stage)")
            if let (button, name) = Self.inside[stage], app.buttons[button].waitForExistence(timeout: 10) {
                for _ in 0..<Self.scrolls where !app.buttons[button].isHittable {
                    app.swipeUp()
                }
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

    /// The Us tab as a paired phone sees it, with the tier lists and quiz cards on the demo's clients.
    @MainActor
    func testUsTab() {
        let app = launch(["-landingGo", "us", "-uitestUs", "paired"])
        shot("us")
        app.swipeUp()
        Thread.sleep(forTimeInterval: Self.settle)
        shot("us-up")
        app.terminate()
    }

    /// The quiz's intro, a choice, the 1-5 scale and the saved page.
    @MainActor
    func testQuizScreens() {
        let app = launch(["-uitestQuiz", "intro"])
        let start = app.buttons["Start"]
        if start.waitForExistence(timeout: Self.sheetOpens) {
            Thread.sleep(forTimeInterval: Self.settle)
            shot("quiz-intro")
            start.tap()
            Thread.sleep(forTimeInterval: Self.settle)
            shot("quiz-choice")
            app.buttons["Dinner out"].firstMatch.tap()
            app.buttons["Continue"].tap()
            Thread.sleep(forTimeInterval: Self.settle)
            shot("quiz-scale")
        }
        app.terminate()

        let saved = launch(["-uitestQuiz", "saved"])
        if saved.buttons["Done"].waitForExistence(timeout: Self.sheetOpens) {
            Thread.sleep(forTimeInterval: Self.settle)
            shot("quiz-saved")
        }
        saved.terminate()
    }

    /// Sudoku's bar: back alone on the leading side, the menu beside close.
    @MainActor
    func testSudokuBar() {
        let app = launch(["-landingGo", "us"])
        // A tap scrolls the shelf of posters to it.
        let poster = app.buttons["usSudoku"]
        if poster.waitForExistence(timeout: Self.sheetOpens) {
            poster.tap()
            Thread.sleep(forTimeInterval: Self.splash)
            shot("sudoku")
        }
        app.terminate()
    }

    /// Settings' widget gallery: the Home Screen widgets, then the Lock Screen.
    @MainActor
    func testWidgetPreviews() {
        let app = launch(["-uitestWidgets", "YES"])
        Thread.sleep(forTimeInterval: Self.settle)
        shot("widgets")
        for index in 1...Self.scrolls {
            app.swipeUp()
            Thread.sleep(forTimeInterval: Self.settle)
            shot("widgets-\(index)")
        }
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
