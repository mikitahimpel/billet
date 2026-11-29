#if DEBUG || LABS_YES
import Testing
import Transport
import Wire
@testable import Billet

@Suite struct LabsPlusTests {
    typealias Machine = LabsPlusMachine

    @Test(arguments: [Machine.State.idle, .done(.year), .failed(.notHere)])
    func aTapRunsTheAction(from state: Machine.State) {
        let (next, outputs) = Machine.transition(state, .tapped(.freeWeek))
        #expect(next == .working(.freeWeek))
        #expect(outputs == [.run(.freeWeek)])
    }

    @Test func theAnswerEndsTheWork() {
        #expect(Machine.transition(.working(.renew), .finished) == (.done(.renew), []))
        #expect(Machine.transition(.working(.end), .failed(.unreachable)) == (.failed(.unreachable), []))
    }

    @Test(arguments: [
        (Machine.State.working(.year), Machine.Event.tapped(.end)),
        (.idle, .finished), (.idle, .failed(.refused)),
        (.done(.year), .finished), (.failed(.refused), .failed(.notHere)),
    ])
    func rejectedEventsChangeNothing(state: Machine.State, event: Machine.Event) {
        let (next, outputs) = Machine.transition(state, event)
        #expect(next == state)
        #expect(outputs.isEmpty)
    }

    @Test func eachActionIsTheMockStoresKindAndOnlyTheStartsMakeANewSubscription() {
        #expect(Machine.Action.allCases.map(\.kind) == [.subscribe, .trial, .renew, .expire])
        #expect(Machine.Action.allCases.filter(\.starts) == [.year, .freeWeek])
        #expect(Machine.failure(.api(.notFound)) == .notHere)
    }

    @Test func aMockTransactionIdFitsTheServersPattern() throws {
        let id = Machine.newTransactionID()
        let pattern = try Regex("^mock-[A-Za-z0-9-]{1,64}$")
        #expect(id.wholeMatch(of: pattern) != nil)
    }
}
#endif
