import XCTest

extension XCTestCase {
    /// Returns once the launch splash has lifted off Home. It lifts when the room is ready: after about 3 s on a Mac,
    /// later on a loaded runner, so a fixed sleep either wastes the difference or comes too early.
    @MainActor
    func waitForTheSplashToLift(in app: XCUIApplication, timeout: TimeInterval = 60) {
        let splash = app.descendants(matching: .any)["launch-splash"]
        XCTAssertTrue(splash.waitForNonExistence(timeout: timeout), "the launch splash should lift")
        // For screenshots: the splash may still be fading over Home when it leaves the tree.
        Thread.sleep(forTimeInterval: Self.splashFade)
    }

    /// The splash's fade out (`HomeView.lift()`, 0.8 s), with a frame or two to spare.
    private static var splashFade: TimeInterval { 1 }
}
