import Foundation
import Sentry

/// Crash and hang reports to Sentry (docs/analytics.md#crashes). The DSN comes from the build (`BILLET_SENTRY_DSN`,
/// Info.plist `SentryDSN`); a build without one never starts the SDK. A Debug build starts it only when also built
/// with `BILLET_SENTRY_IN_DEBUG=YES`.
///
/// A report carries the crash, its stack, the device and app versions and the IP address Sentry sees it arrive from,
/// from which Sentry derives a coarse location (docs/privacy.md). Nothing else about the person: no account, pair,
/// name or install id, no breadcrumbs, screenshots, view hierarchy, replay, requests or sessions.
nonisolated enum CrashReports {
    static let dsnKey = "SentryDSN"
    static let inDebugKey = "SentryInDebug"

    /// Which kind of build is running, reported as the Sentry environment.
    enum Build: Equatable {
        case debug
        case testFlight
        case appStore

        static var current: Build {
            #if DEBUG
            .debug
            #else
            Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? .testFlight : .appStore
            #endif
        }

        var environment: String {
            switch self {
            case .debug: "debug"
            case .testFlight: "testflight"
            case .appStore: "appstore"
            }
        }
    }

    /// MetricKit's diagnostics, sent besides what the SDK catches in the process. A crash can show up twice, once from
    /// the crash handler and once from MetricKit; MetricKit also sees terminations the handler cannot.
    static let metricKitReports: Set<SentryMetricKit.DiagnosticReport> = [
        .crash, .hang, .cpuException, .diskWriteException, .appLaunch,
    ]

    /// The DSN to report to, or nil when this build reports nothing.
    static func dsn(info: [String: Any]?, build: Build) -> String? {
        guard let dsn = (info?[dsnKey] as? String)?.trimmingCharacters(in: .whitespaces), !dsn.isEmpty else {
            return nil
        }
        switch build {
        case .debug:
            return (info?[inDebugKey] as? String) == "YES" ? dsn : nil
        case .testFlight, .appStore:
            return dsn
        }
    }

    /// Starts the SDK when the build has a DSN. Call once, first thing at launch, so the crash handler is in place early.
    static func start(info: [String: Any]? = Bundle.main.infoDictionary, build: Build = .current) {
        guard let dsn = dsn(info: info, build: build) else { return }
        SentrySDK.start { options in configure(options, dsn: dsn, build: build) }
    }

    static func configure(_ options: Options, dsn: String, build: Build) {
        options.dsn = dsn
        options.environment = build.environment
        // With it off the SDK tells Sentry not to take the sender's IP address. In this SDK it touches nothing else that
        // is on here (logs, metrics and replay are off below), and `scrub` drops the install id it would add.
        options.sendDefaultPii = true

        options.enableCrashHandler = true
        options.enableAppHangTracking = true
        options.enableWatchdogTerminationTracking = true
        options.enableMetricKit = true
        options.enableMetricKitRawPayload = false
        options.experimental.metrickit.enabledDiagnosticReports = metricKitReports

        // Slow launches come from MetricKit, so nothing is traced: no spans, and no trace headers on our requests.
        options.tracesSampleRate = nil
        options.enableAutoPerformanceTracing = false
        options.enableNetworkTracking = false
        options.enableFileIOTracing = false
        options.enableCoreDataTracing = false
        options.enableUIViewControllerTracing = false
        options.enableUserInteractionTracing = false
        options.tracePropagationTargets = []
        options.enableCaptureFailedRequests = false

        options.enableAutoSessionTracking = false
        options.enableLogs = false
        options.attachScreenshot = false
        options.attachViewHierarchy = false
        options.sessionReplay.sessionSampleRate = 0
        options.sessionReplay.onErrorSampleRate = 0
        options.enableAutoBreadcrumbTracking = false
        options.enableNetworkBreadcrumbs = false
        options.maxBreadcrumbs = 0
        options.beforeBreadcrumb = { _ in nil }
        options.beforeSend = { scrub($0) }
    }

    /// Sentry replaces this with the address the event arrives from.
    static let inferredAddress = "{{auto}}"

    /// Whatever the SDK or a future integration adds, the event leaves with no request, breadcrumbs or extras, and a user
    /// that is only the address Sentry fills in: no id, name or email.
    static func scrub(_ event: Event) -> Event {
        event.request = nil
        event.breadcrumbs = nil
        event.extra = nil
        let sender = User()
        sender.ipAddress = inferredAddress
        event.user = sender
        return event
    }
}
