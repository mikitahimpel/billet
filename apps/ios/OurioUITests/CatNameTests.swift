import XCTest

/// The cat's sheet renames her: the new name heads the sheet and the Home button's words, and it outlives a relaunch.
final class CatNameTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testRenamingTheCatOnHerSheet() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES",
                                "-uitestNoHints", "YES"]
        app.launch()

        let pet = app.buttons["pet"]
        XCTAssertTrue(pet.waitForExistence(timeout: 60), "the cat's button should show")
        let splash = app.descendants(matching: .any)["launch-splash"]
        XCTAssertTrue(splash.waitForNonExistence(timeout: 30), "the launch splash should lift")
        pet.tap()

        let rename = app.buttons["renameCat"]
        if !rename.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(rename.waitForExistence(timeout: 15), "the sheet should offer her name")
        rename.tap()

        let field = app.textFields["catNameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the name sheet should open on its field")
        let name = "Biscuit \(Int.random(in: 100...999))"
        field.tap()
        field.clearAndType(name + "\n")

        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "saving should close the name sheet")
        XCTAssertTrue(app.buttons["renameCat"].staticTexts[name].waitForExistence(timeout: 10),
                      "her sheet should show the new name")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["pet"].waitForExistence(timeout: 60), "the cat's button should show again")
        XCTAssertEqual(app.buttons["pet"].label, "\(name)'s needs", "the new name should outlive a relaunch")
    }
}

private extension XCUIElement {
    func clearAndType(_ text: String) {
        let current = (value as? String) ?? ""
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        typeText(text)
    }
}
