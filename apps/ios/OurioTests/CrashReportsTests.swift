import Foundation
import Sentry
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

    @Test func aReportKeepsOnlyTheAddressSentryInfers() {
        let event = Event(level: .fatal)
        let user = User(userId: "install-id")
        user.email = "ana@example.com"
        user.username = "ana"
        user.ipAddress = "203.0.113.7"
        event.user = user
        event.extra = ["note": "quokka"]
        event.breadcrumbs = [Breadcrumb(level: .info, category: "ui")]

        let scrubbed = CrashReports.scrub(event)

        #expect(scrubbed.user?.ipAddress == CrashReports.inferredAddress)
        #expect(scrubbed.user?.userId == nil)
        #expect(scrubbed.user?.email == nil)
        #expect(scrubbed.user?.username == nil)
        #expect(scrubbed.extra == nil)
        #expect(scrubbed.breadcrumbs == nil)
    }

    @Test func theSdkLetsSentryTakeTheAddress() {
        let options = Options()
        CrashReports.configure(options, dsn: dsn, build: .appStore)
        #expect(options.sendDefaultPii)
        #expect(options.enableLogs == false)
        #expect(options.sessionReplay.sessionSampleRate == 0)
        #expect(options.sessionReplay.onErrorSampleRate == 0)
    }

    @Test func theEnvironmentNamesTheBuild() {
        #expect(CrashReports.Build.debug.environment == "debug")
        #expect(CrashReports.Build.testFlight.environment == "testflight")
        #expect(CrashReports.Build.appStore.environment == "appstore")
    }
}
