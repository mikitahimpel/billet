import Testing
import Transport
import Wire

@testable import FeaturePairing

private typealias M = BlockedListMachine

private let ben = BlockedPerson(userId: UserId("user-ben"), displayName: "Ben", at: 2)
private let cal = BlockedPerson(userId: UserId("user-cal"), at: 1)

struct BlockedListMachineTests {
  @Test func appearingListsAndALoadedListShowsThem() {
    var (state, outputs) = M.transition(.loading, .appeared)
    #expect(state == .loading)
    #expect(outputs == [.list])
    (state, outputs) = M.transition(state, .listed([ben, cal]))
    #expect(state == .loaded([ben, cal], unblocking: nil, failed: false))
    #expect(outputs.isEmpty)
  }

  @Test func aFailedListCanBeRetried() {
    var (state, _) = M.transition(.loading, .listFailed)
    #expect(state == .unavailable)
    let outputs: [M.Output]
    (state, outputs) = M.transition(state, .retried)
    #expect(state == .loading)
    #expect(outputs == [.list])
  }

  @Test func unblockingTakesThePersonOffTheListOnceTheServerAgrees() {
    let loaded = M.State.loaded([ben, cal], unblocking: nil, failed: false)
    var (state, outputs) = M.transition(loaded, .unblockTapped(ben.userId))
    #expect(state == .loaded([ben, cal], unblocking: ben.userId, failed: false))
    #expect(outputs == [.unblock(ben.userId)])
    (state, outputs) = M.transition(state, .unblocked(ben.userId))
    #expect(state == .loaded([cal], unblocking: nil, failed: false))
    #expect(outputs.isEmpty)
  }

  @Test func aFailedUnblockKeepsThePersonAndSaysSo() {
    let out = M.State.loaded([ben], unblocking: ben.userId, failed: false)
    #expect(
      M.transition(out, .unblockFailed(ben.userId)).0
        == .loaded([ben], unblocking: nil, failed: true))
  }

  @Test(arguments: [
    (M.State.loading, M.Event.unblockTapped(ben.userId)),
    (.loading, .unblocked(ben.userId)),
    (.loading, .retried),
    (.unavailable, .appeared),
    (.unavailable, .listed([ben])),
    (.loaded([ben], unblocking: nil, failed: false), .appeared),
    (.loaded([ben], unblocking: nil, failed: false), .listed([])),
    (.loaded([ben], unblocking: nil, failed: false), .unblockTapped(cal.userId)),
    (.loaded([ben], unblocking: nil, failed: false), .unblocked(ben.userId)),
    (.loaded([ben, cal], unblocking: ben.userId, failed: false), .unblockTapped(cal.userId)),
    (.loaded([ben, cal], unblocking: ben.userId, failed: false), .unblocked(cal.userId)),
  ])
  fileprivate func eventsThatDoNotFitChangeNothing(state: M.State, event: M.Event) {
    let (next, outputs) = M.transition(state, event)
    #expect(next == state)
    #expect(outputs.isEmpty)
  }

  @Test func theModelListsAndUnblocksThroughTheServer() async {
    var api = APIClient.offline
    api.listBlocked = { () async throws(TransportError) in BlockedResponse(blocked: [ben]) }
    api.unblock = { (_) async throws(TransportError) in }
    let model = await BlockedListModel(api: api)
    await model.appeared()
    await model.settled()
    #expect(await model.state == .loaded([ben], unblocking: nil, failed: false))
    await model.unblock(ben.userId)
    await model.settled()
    #expect(await model.state == .loaded([], unblocking: nil, failed: false))
  }
}
