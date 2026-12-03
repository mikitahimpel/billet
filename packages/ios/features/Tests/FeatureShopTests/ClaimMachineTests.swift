import Testing
import Transport
import Wire

@testable import FeatureShop

nonisolated private let code = "K7QM4R2XHP"
nonisolated private let blank = ClaimMachine.Entry()
nonisolated private let filled = ClaimMachine.Entry(code: code)
nonisolated private let refused = ClaimMachine.Entry(code: code, failure: .used)
nonisolated private let response = WebClaimResponse(
  productId: "com.ourio.app.plus.yearly", expiresAt: 1_800_000_000_000)

@Suite struct ClaimMachineTests {
  typealias Machine = ClaimMachine

  nonisolated static let all: [Machine.State] = [
    .idle, .checking, .closed, .open(blank), .open(filled), .open(refused), .claiming(filled),
    .claimed(response),
  ]
  nonisolated static let events: [Machine.Event] = [
    .appeared, .checked(open: true), .checked(open: false), .checkFailed, .typed(code),
    .claimTapped, .claimed(response), .refused(.used),
  ]

  /// Every pairing the table takes; everything else must leave the state as it is.
  nonisolated static let accepted:
    [(Machine.State, Machine.Event, Machine.State, [Machine.Output])] = [
      (.idle, .appeared, .checking, [.check]),
      (.closed, .appeared, .checking, [.check]),
      (.checking, .checked(open: true), .open(blank), []),
      (.checking, .checked(open: false), .closed, []),
      (.checking, .checkFailed, .idle, []),
      (.open(blank), .typed(code), .open(filled), []),
      (.open(filled), .typed(code), .open(filled), []),
      (.open(refused), .typed(code), .open(filled), []),
      (.open(filled), .claimTapped, .claiming(filled), [.claim(code)]),
      (.open(refused), .claimTapped, .claiming(filled), [.claim(code)]),
      (.claiming(filled), .claimed(response), .claimed(response), []),
      (.claiming(filled), .refused(.used), .open(refused), []),
    ]

  @Test(arguments: accepted.indices)
  func theTableTakes(_ index: Int) {
    let (state, event, next, outputs) = Self.accepted[index]
    #expect(Machine.transition(state, event) == (next, outputs))
  }

  @Test(arguments: all)
  func everyOtherPairingIsRefused(_ state: Machine.State) {
    for event in Self.events
    where !Self.accepted.contains(where: { $0.0 == state && $0.1 == event }) {
      #expect(Machine.transition(state, event) == (state, []), "\(state) \(event)")
    }
  }

  @Test func anUnfinishedCodeIsNotSent() {
    let short = Machine.Entry(code: "K7QM4")
    #expect(Machine.transition(.open(short), .claimTapped) == (.open(short), []))
  }

  @Test func theFieldKeepsOnlyACodesSymbolsAndLength() {
    let (next, _) = Machine.transition(.open(blank), .typed("k7qm4-r2xhp-0OI-EXTRA"))
    #expect(next == .open(.init(code: "K7QM4R2XHP")))
  }

  @Test func onlyAnOfferedClaimShows() {
    #expect(Machine.State.open(blank).isOffered)
    #expect(Machine.State.claimed(response).isOffered)
    #expect(!Machine.State.closed.isOffered)
    #expect(!Machine.State.idle.isOffered)
    #expect(!Machine.State.checking.isOffered)
  }

  nonisolated static let pastes: [(String, String?)] = [
    ("K7QM4R2XHP", code), ("k7qm4 r2xhp", code), ("K7QM4-R2XHP", code),
    ("https://ourio-api.example.workers.dev/c/K7QM4R2XHP", code),
    ("Your code: K7QM4R2XHP, for 30 days", code),
    ("Here it is https://api.example/c/k7qm4r2xhp", code),
    ("https://api.example/i/K7QM4R2XHP", nil), ("K7QM4", nil), ("K7QM4R2XH0", nil),
  ]

  @Test(arguments: pastes)
  func findsTheCodeInWhatWasPasted(_ text: String, _ expected: String?) {
    #expect(ClaimInput.code(in: text) == expected)
  }

  @Test(arguments: [
    (TransportError.api(.notFound), ClaimFailure.unknownCode), (.status(404), .unknownCode),
    (.status(409), .used), (.api(.subscriptionTaken), .used), (.status(403), .notAllowed),
    (.network("offline"), .unavailable), (.status(503), .unavailable),
  ])
  func readsTheServersRefusal(_ error: TransportError, _ failure: ClaimFailure) {
    #expect(ClaimFailure(error) == failure)
  }
}
