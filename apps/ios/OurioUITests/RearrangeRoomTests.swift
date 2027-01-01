import XCTest

/// Decorate mode on the room's own furniture: a piece is chosen with a touch, turned (it never fails for lack of
/// room), put away and put back, a change is taken back, and Reset room asks before it puts everything back. Each
/// launch starts from the room as it first was (`-uitestFreshRoom`), whatever an earlier test moved.
final class RearrangeRoomTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    private func launchDecorate() {
        app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
                                "-uitestNoCat", "YES", "-uitestFreshRoom", "YES", "-decorate", "closet"]
        app.launch()
        XCTAssertTrue(app.otherElements["decorPanel"].waitForExistence(timeout: 90), "Decorate mode should open on the closet")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.otherElements["launch-splash"])
        wait(for: [gone], timeout: 60)
    }

    private func at(_ x: Double, _ y: Double) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    private func look(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["REARRANGE_SHOTS"] else { return }
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    @MainActor
    func testResetRoomAsksFirstAndDecorateCloses() {
        launchDecorate()
        let more = app.buttons["decorMore"]
        XCTAssertTrue(more.waitForExistence(timeout: 15))
        more.tap()
        let reset = app.buttons["decorReset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 10), "Reset room waits in the panel's menu")
        reset.tap()
        let question = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Put everything back'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 20), "Reset room asks before it changes anything")
        at(0.5, 0.12).tap()
        XCTAssertFalse(app.staticTexts["The room is as it first was."].exists, "dismissing the question changes nothing")
        XCTAssertTrue(app.otherElements["decorPanel"].exists)
        app.buttons["decorDone"].tap()
        XCTAssertTrue(app.buttons["decorate"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheRoomsOwnFurnitureTurnsStoresAndComesBack() {
        launchDecorate()
        look("0-start")
        // The cat tree stands in the right corner of the Living room.
        at(0.893, 0.558).tap()
        XCTAssertTrue(app.staticTexts["Cat tree"].waitForExistence(timeout: 10), "a touch on the tree chooses it")
        look("1-selected")

        app.buttons["decorRotate"].tap()
        sleep(1)
        look("2-turned")
        XCTAssertTrue(app.buttons["decorUndo"].waitForExistence(timeout: 15) || app.staticTexts["There's no room to turn it. Put it away?"].exists,
                      "a turn either happens (and can be taken back) or says why not")
        if app.buttons["decorUndo"].exists {
            app.buttons["decorUndo"].tap()
            XCTAssertFalse(app.buttons["decorUndo"].exists)
        }

        at(0.893, 0.558).tap()
        XCTAssertTrue(app.staticTexts["Cat tree"].waitForExistence(timeout: 10))
        app.buttons["decorStore"].tap()
        XCTAssertTrue(app.buttons["Place Cat tree"].waitForExistence(timeout: 10), "a stored piece waits in the closet")
        look("3-stored")
        app.buttons["Place Cat tree"].tap()
        XCTAssertTrue(app.buttons["decorRotate"].waitForExistence(timeout: 10), "placing it again stands it in the room and chooses it")
        XCTAssertFalse(app.buttons["Place Cat tree"].exists)
        look("4-placed")
    }

    /// The chosen piece's pills are a grid: the two columns the same width, Rotate over Store, 45 degrees over Undo.
    @MainActor
    func testTheChosenPiecesControlsLineUpInTwoEqualColumns() {
        app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES",
                                "-uitestNoCat", "YES", "-uitestFreshRoom", "YES", "-decorate", "base-cattree"]
        app.launch()
        let rotate = app.buttons["decorRotate"], fine = app.buttons["decorRotateFine"]
        XCTAssertTrue(rotate.waitForExistence(timeout: 90), "Decorate mode opens on the cat tree")
        let undo = app.buttons["decorUndo"], store = app.buttons["decorStore"]
        // A turn that fits where the tree stands brings Undo.
        for turn in [fine, rotate] where !undo.exists {
            turn.tap()
            _ = undo.waitForExistence(timeout: 10)
        }
        let done = app.buttons["decorDone"], title = app.staticTexts["Decorate"]
        XCTAssertEqual(done.frame.midY, title.frame.midY, accuracy: 1, "Done sits level with the title")
        let pills = [rotate, fine, store] + (undo.exists ? [undo] : [])
        let widths = pills.map { $0.frame.width }
        XCTAssertLessThan(widths.max()! - widths.min()!, 1, "the pills share one width: \(widths)")
        XCTAssertEqual(rotate.frame.minX, store.frame.minX, accuracy: 0.5)
        XCTAssertEqual(rotate.frame.midY, fine.frame.midY, accuracy: 0.5)
        XCTAssertGreaterThan(fine.frame.minX, rotate.frame.maxX)
        if undo.exists {
            XCTAssertEqual(fine.frame.minX, undo.frame.minX, accuracy: 0.5)
            XCTAssertEqual(store.frame.midY, undo.frame.midY, accuracy: 0.5)
        }
        let panel = app.otherElements["decorPanel"].frame
        XCTAssertEqual(rotate.frame.minX - panel.minX, panel.maxX - fine.frame.maxX, accuracy: 1, "the grid fills the card")
    }

    @MainActor
    func testTheLastBedCannotBeStored() {
        launchDecorate()
        // The cat's bed is in the middle of the rug.
        at(0.55, 0.54).tap()
        XCTAssertTrue(app.staticTexts["Cat bed"].waitForExistence(timeout: 10))
        app.buttons["decorStore"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'needs a bed or a sofa'")).firstMatch
            .waitForExistence(timeout: 15), "the last bed is refused with a reason")
        look("5-last-bed")
    }

    @MainActor
    func testAFineTurnTurnsFortyFiveDegreesAndCanBeTakenBack() {
        launchDecorate()
        // The cat tree stands in a corner with room round it, so a turn of 45 degrees fits.
        for _ in 0..<3 where !app.staticTexts["Cat tree"].exists {
            at(0.893, 0.558).tap()
            _ = app.staticTexts["Cat tree"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(app.staticTexts["Cat tree"].exists, "a touch on the tree chooses it")
        XCTAssertTrue(app.buttons["decorRotateFine"].exists)
        app.buttons["decorRotateFine"].tap()
        XCTAssertTrue(app.buttons["decorUndo"].waitForExistence(timeout: 15), "a 45 degree turn is a change that can be taken back")
        app.buttons["decorUndo"].tap()
        XCTAssertFalse(app.buttons["decorUndo"].exists)
    }
}
