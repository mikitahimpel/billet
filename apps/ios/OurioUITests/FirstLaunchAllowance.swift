import XCTest

/// Gives the run's first test the longest allowance xcodebuild permits, and every later test the usual one.
///
/// The first app launch on a just-booted Simulator waits one to three minutes for SpringBoard and the notification
/// daemon, which are busy with post-boot work; XCTest waits 60 s for the app to idle and then takes a spindump. The
/// test that happens to run first pays for it: DrawCloseTests passed its own steps in 12 s yet went past 3 minutes
/// (run 47574484276). Launching the app before the tests instead left the runner without its iOS runtime
/// (run 47587306805). Skipped tests never launch the app, so the allowance holds until a test finishes unskipped.
///
/// The bundle's principal class (NSPrincipalClass in project.yml), so XCTest creates it before any test runs.
final class FirstLaunchAllowance: NSObject, XCTestObservation {
    /// CI's `-maximum-test-execution-time-allowance`; a larger value is cut to it.
    private static let allowance: TimeInterval = 300

    private var settled = false

    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
    }

    func testCaseWillStart(_ testCase: XCTestCase) {
        guard !settled else { return }
        testCase.executionTimeAllowance = Self.allowance
    }

    func testCaseDidFinish(_ testCase: XCTestCase) {
        guard let run = testCase.testRun, run.skipCount == 0 else { return }
        settled = true
    }
}
