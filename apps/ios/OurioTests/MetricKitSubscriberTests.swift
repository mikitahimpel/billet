#if DEBUG || LABS_YES
import Foundation
import MetricKit
import Testing
@testable import Billet

/// MetricKit calls its subscribers on a queue of its own. A subscriber left on the app target's default main actor
/// traps there, in Release too, so each one is called the way MetricKit calls it: from a background queue, through
/// the Objective-C protocol. A regression ends the test run with a crash.
@Suite struct MetricKitSubscriberTests {
    @Test func metricsReceiverTakesPayloadsOffTheMainThread() async {
        let defaults = UserDefaults(suiteName: "MetricKitSubscriberTests.metrics")!
        let receiver = MetricsReceiver(defaults: defaults) { _ in }
        await Self.callOffMain(receiver) { subscriber in
            let call: (([MXMetricPayload]) -> Void)? = subscriber.didReceive
            call?([])
        }
    }

    @Test func diagnosticsRecorderTakesPayloadsOffTheMainThread() async {
        let recorder = DiagnosticsRecorder(folder: Self.folder())
        await Self.callOffMain(recorder) { subscriber in
            let call: (([MXDiagnosticPayload]) -> Void)? = subscriber.didReceive
            call?([])
        }
    }

    @Test func keepsTheNewestReportsOnly() throws {
        let recorder = DiagnosticsRecorder(folder: Self.folder())
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for day in 0..<(DiagnosticsRecorder.kept + 5) {
            let end = start.addingTimeInterval(Double(day) * 86_400)
            recorder.save(Data("{}".utf8), name: DiagnosticsRecorder.fileName(end: end, kinds: ["crash"]))
        }
        recorder.didReceive([])

        let names = recorder.files().map(\.lastPathComponent)
        #expect(names.count == DiagnosticsRecorder.kept)
        let newest = start.addingTimeInterval(Double(DiagnosticsRecorder.kept + 4) * 86_400)
        #expect(names.first == DiagnosticsRecorder.fileName(end: newest, kinds: ["crash"]))
    }

    @Test func namesSayWhatAReportHolds() {
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(DiagnosticsRecorder.fileName(end: end, kinds: ["crash", "hang"]) == "2027-01-15T08-00-00Z-crash-hang.json")
        #expect(DiagnosticsRecorder.fileName(end: end, kinds: []) == "2027-01-15T08-00-00Z-other.json")
    }

    private static func folder() -> URL {
        URL.temporaryDirectory.appending(path: "diagnostics-\(UUID().uuidString)")
    }

    private static func callOffMain<Subscriber: MXMetricManagerSubscriber & Sendable>(
        _ subscriber: Subscriber, _ call: @escaping @Sendable (any MXMetricManagerSubscriber) -> Void
    ) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                #expect(!Thread.isMainThread)
                call(subscriber)
                done.resume()
            }
        }
    }
}
#endif
