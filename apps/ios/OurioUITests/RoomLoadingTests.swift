import XCTest

/// While the room loads, one thing stands in its place and takes the touch: a drag that reached the live room under a
/// still one turned it, and two rooms showed at once.
final class RoomLoadingTests: XCTestCase {
    @MainActor
    func testWhatStandsInTheRoomsPlaceTakesTheDrag() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] != nil, "needs a Simulator that can draw")
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoHints", "YES"]
        app.launch()

        // The launch: the splash, never a picture of the room.
        let splash = app.otherElements["launch-splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 30), "a launch opens on the splash")
        XCTAssertTrue(splash.isHittable, "the splash takes the touch while the room loads")
        drag(across: app)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: splash)
        wait(for: [gone], timeout: 60)

        // Back from another tab: the cover over the room, while it stands, takes the touch too.
        app.buttons["Shop"].tap()
        Thread.sleep(forTimeInterval: 3)
        app.buttons["World"].tap()
        let cover = app.otherElements["room-cover"]
        if cover.waitForExistence(timeout: 2) {
            XCTAssertTrue(cover.isHittable, "the cover takes the touch while it stands")
            drag(across: app)
        }
    }

    private func drag(across app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.55))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.55))
        from.press(forDuration: 0.05, thenDragTo: to)
    }
}
