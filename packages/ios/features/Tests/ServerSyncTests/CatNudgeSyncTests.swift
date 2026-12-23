import Synchronization
import Testing
import Transport
import Wire

@testable import ServerSync

@MainActor
@Suite struct CatNudgeSyncTests {
  final class Phone: Sendable {
    let on = Mutex(true)
    let pending = Mutex(false)
    let sent = Mutex<[SetCatNudgesRequest]>([])
    let failure = Mutex<TransportError?>(nil)

    func sync() -> CatNudgeSync {
      CatNudgeSync(
        send: { [self] (request) async throws(TransportError) in
          if let failure = failure.withLock({ $0 }) { throw failure }
          sent.withLock { $0.append(request) }
        },
        isOn: { [self] in on.withLock { $0 } },
        isPending: { [self] in pending.withLock { $0 } },
        setPending: { [self] value in pending.withLock { $0 = value } })
    }
  }

  @Test func aChangeGoesAtOnceAndLeavesNothingPending() async {
    let phone = Phone()
    phone.on.withLock { $0 = false }
    await phone.sync().changed()
    #expect(phone.sent.withLock { $0 } == [SetCatNudgesRequest(on: false)])
    #expect(!phone.pending.withLock { $0 })
  }

  @Test(arguments: [
    TransportError.network("offline"), .status(503), .api(.notFound), .api(.unauthorized),
  ])
  func aChangeTheServerCouldTakeLaterStaysPending(_ failure: TransportError) async {
    let phone = Phone()
    phone.failure.withLock { $0 = failure }
    await phone.sync().changed()
    #expect(phone.pending.withLock { $0 })

    phone.failure.withLock { $0 = nil }
    await phone.sync().resend()
    #expect(phone.sent.withLock { $0 } == [SetCatNudgesRequest(on: true)])
    #expect(!phone.pending.withLock { $0 })
  }

  @Test(arguments: [TransportError.api(.invalidRequest), .status(400), .decoding])
  func anAnswerThatWouldRepeatIsDropped(_ failure: TransportError) async {
    let phone = Phone()
    phone.failure.withLock { $0 = failure }
    await phone.sync().changed()
    #expect(!phone.pending.withLock { $0 })
  }

  @Test func resendSendsNothingWhenNothingIsPending() async {
    let phone = Phone()
    await phone.sync().resend()
    #expect(phone.sent.withLock { $0 }.isEmpty)
  }
}
