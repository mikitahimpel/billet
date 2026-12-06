import XCTest

/// Stills of A way up as its cat's line changes, for a person to check by eye that the shelf and the controls
/// under it stay in place. Runs only when UISHOTS is set; the stills are attachments of the test result, and
/// PNG files too when UISHOTS_DIR names a folder.
final class WayUpWalkShots: XCTestCase {
    /// The launch splash covers the screen for a few seconds; the first, cold launch takes longer.
    private static let splash: TimeInterval = 9
    private static let settle: TimeInterval = 1.5
    /// The Us tab and the sheet come up slowly on a busy Mac.
    private static let opens: TimeInterval = 60

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UISHOTS"] == "1", "shots run only when asked for")
    }

    @MainActor
    func testWayUpLines() {
        let app = launch(["-landingGo", "us"])
        let poster = app.buttons["usShelf"]
        guard poster.waitForExistence(timeout: Self.opens) else { return XCTFail("no A way up poster") }
        poster.tap()
        let begin = app.buttons["shelfBegin"]
        guard begin.waitForExistence(timeout: Self.opens) else { return XCTFail("no Start a shelf") }
        begin.tap()
        let board = app.otherElements["shelfBoard"].firstMatch
        _ = board.waitForExistence(timeout: Self.opens)
        pause()
        shot("1-start")

        let pieces = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shelfPiece'"))
        pieces.element(boundBy: 0).tap()
        pause()
        shot("2-picked")

        // The door square, bottom right, is never free: the cat's short "door" line.
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.94)).tap()
        pause()
        shot("3-refused")

        app.buttons["shelfAsk"].tap()
        pause()
        shot("4-asked")
        app.terminate()
    }

    private func pause() { Thread.sleep(forTimeInterval: Self.settle) }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
        ]
        app.launchArguments += arguments
        if let size = ProcessInfo.processInfo.environment["UISHOTS_TEXT"], !size.isEmpty {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launch()
        Thread.sleep(forTimeInterval: Self.splash)
        return app
    }

    @MainActor
    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["UISHOTS_DIR"] else { return }
        let prefix = environment["UISHOTS_PREFIX"] ?? "shot"
        let file = URL(fileURLWithPath: folder).appendingPathComponent("\(prefix)-\(name).png")
        try? screenshot.pngRepresentation.write(to: file)
    }
}
