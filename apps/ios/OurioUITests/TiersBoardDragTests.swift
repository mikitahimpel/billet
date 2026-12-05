import XCTest

/// Cards on the tier lists board move by a real drag: from the tray into a row, between rows and back to the tray.
/// The board once used the system's drag and drop, which waits for a long press and lost the touch to the sheet.
final class TiersBoardDragTests: XCTestCase {
    /// How long the finger rests before it moves: shorter than any long press, so the drag must start at once.
    private static let touchDown: TimeInterval = 0.05

    @MainActor
    private func openBoard() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
            "-uitestTiers", "ranking",
        ]
        app.launch()
        let rank = app.buttons["Rank"]
        XCTAssertTrue(rank.waitForExistence(timeout: 60), "tier lists' sheet did not open")
        rank.tap()
        XCTAssertTrue(app.otherElements["tiersLane-s"].waitForExistence(timeout: 10), "the board did not open")
        return app
    }

    @MainActor
    private func drag(_ card: XCUIElement, to target: XCUIElement) {
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = target.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: Self.touchDown, thenDragTo: end)
    }

    @MainActor
    func testACardDraggedFromTheTrayLandsInTheRow() {
        let app = openBoard()
        let pizza = app.buttons["tiersCard-pizza"]
        XCTAssertEqual(pizza.label, "Pizza, not placed")
        drag(pizza, to: app.otherElements["tiersLane-s"])
        XCTAssertTrue(
            app.buttons["Pizza, in row S"].waitForExistence(timeout: 5), "the dragged card is not in row S")
        XCTAssertTrue(app.staticTexts["1 of 12"].exists, "the count did not move")
    }

    @MainActor
    func testACardMovesBetweenRowsAndBackToTheTray() {
        let app = openBoard()
        drag(app.buttons["tiersCard-ramen"], to: app.otherElements["tiersLane-a"])
        XCTAssertTrue(app.buttons["Ramen, in row A"].waitForExistence(timeout: 5))
        drag(app.buttons["tiersCard-ramen"], to: app.otherElements["tiersLane-d"])
        XCTAssertTrue(app.buttons["Ramen, in row D"].waitForExistence(timeout: 5), "the card did not move rows")
        drag(app.buttons["tiersCard-ramen"], to: app.otherElements["tiersTray"])
        XCTAssertTrue(app.buttons["Ramen, not placed"].waitForExistence(timeout: 5), "the card did not go back")
    }

    @MainActor
    func testATapOnACardAndThenARowStillPlacesIt() {
        let app = openBoard()
        app.buttons["tiersCard-tacos"].tap()
        app.otherElements["tiersLane-b"].tap()
        XCTAssertTrue(app.buttons["Tacos, in row B"].waitForExistence(timeout: 5))
    }
}
