import Foundation
import Testing
@testable import Billet

struct CrashReportsTests {
    private let dsn = "https://0123456789abcdef0123456789abcdef@o1.ingest.de.sentry.io/2"

    @Test func aReleaseBuildWithADSNReports() {
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: dsn], build: .testFlight) == dsn)
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: " \(dsn) "], build: .appStore) == dsn)
    }

    @Test func noDSNMeansNoReports() {
        // An unset build setting reaches Info.plist as the empty string.
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: ""], build: .appStore) == nil)
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: "  "], build: .testFlight) == nil)
        #expect(CrashReports.dsn(info: [:], build: .appStore) == nil)
        #expect(CrashReports.dsn(info: nil, build: .appStore) == nil)
    }

    @Test func aDebugBuildReportsOnlyWhenAskedTo() {
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: dsn], build: .debug) == nil)
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: dsn, CrashReports.inDebugKey: ""], build: .debug) == nil)
        #expect(CrashReports.dsn(info: [CrashReports.dsnKey: dsn, CrashReports.inDebugKey: "YES"], build: .debug) == dsn)
    }

    @Test func theEnvironmentNamesTheBuild() {
        #expect(CrashReports.Build.debug.environment == "debug")
        #expect(CrashReports.Build.testFlight.environment == "testflight")
        #expect(CrashReports.Build.appStore.environment == "appstore")
    }
}
