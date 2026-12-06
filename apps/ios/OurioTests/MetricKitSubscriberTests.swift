import Foundation
import MetricKit
import Testing
@testable import Billet

/// MetricKit calls its subscribers on a queue of its own. A subscriber left on the app target's default main actor
/// traps there, in Release too, so it is called the way MetricKit calls it: from a background queue, through the
/// Objective-C protocol. A regression ends the test run with a crash.
@Suite struct MetricKitSubscriberTests {
    @Test func metricsReceiverTakesPayloadsOffTheMainThread() async {
        let defaults = UserDefaults(suiteName: "MetricKitSubscriberTests.metrics")!
        let receiver = MetricsReceiver(defaults: defaults) { _ in }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                #expect(!Thread.isMainThread)
                let subscriber: any MXMetricManagerSubscriber = receiver
                let call: (([MXMetricPayload]) -> Void)? = subscriber.didReceive
                call?([])
                done.resume()
            }
        }
    }
}
