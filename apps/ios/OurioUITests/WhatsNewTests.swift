import XCTest

/// The What's new sheet after an update from 1.0: it comes up over Home once, and never after it is closed.
final class WhatsNewTests: XCTestCase {
    /// A phone that finished onboarding on 1.0, which saved no version; the second launch reads what the first saved.
    private static let updated = ["-onboardingDone", "YES", "-uitestWhatsNew", "YES", "-uitestNoRoom", "YES",
                                  "-uitestStill", "YES", "-uitestNoHints", "YES"]

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launch()
        XCTAssertTrue(app.buttons["coins"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)
        return app
    }

    @MainActor
    func testAnUpdateShowsItOnceAndContinueClosesItForGood() {
        let app = launch(Self.updated + ["-whatsNewSeenVersion", "1.0.0"])
        let continueButton = app.buttons["whats-new-continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 15), "the sheet should come up over Home")
        XCTAssertTrue(app.descendants(matching: .any)["whats-new-tier-lists"].exists)
        continueButton.tap()
        XCTAssertTrue(continueButton.waitForNonExistence(timeout: 10), "Continue should close the sheet")

        app.terminate()
        let again = launch(Self.updated)
        XCTAssertFalse(again.buttons["whats-new-continue"].waitForExistence(timeout: 5), "it should not come back")
    }

    @MainActor
    func testALaunchThatSkipsOnboardingByArgumentShowsNothing() {
        let app = launch(["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES",
                          "-uitestNoHints", "YES", "-whatsNewSeenVersion", "1.0.0"])
        XCTAssertFalse(app.buttons["whats-new-continue"].waitForExistence(timeout: 5))
    }
}
