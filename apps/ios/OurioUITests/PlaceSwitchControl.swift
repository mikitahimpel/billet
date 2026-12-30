import XCTest

/// The header's place switch: one capsule naming the place, whose menu lists them all.
struct PlaceSwitchControl {
    let capsule: XCUIElement
    private let app: XCUIApplication

    init(_ app: XCUIApplication, identifier: String = "roomSwitch") {
        self.app = app
        capsule = app.buttons[identifier]
    }

    var chosen: String? { capsule.value as? String }

    /// Opens the menu and picks `place`, then waits for the capsule to name it.
    func choose(_ place: String, timeout: TimeInterval = 15) {
        capsule.tap()
        let item = app.buttons[place].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the menu lists \(place)")
        item.tap()
        let named = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", place), object: capsule)
        XCTAssertEqual(XCTWaiter.wait(for: [named], timeout: timeout), .completed, "the switch names \(place)")
    }
}
