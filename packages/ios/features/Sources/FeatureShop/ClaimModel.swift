import BilletKit
import Foundation
import Observation
import Transport
import Wire

/// The claim code's state for the Settings row and the sheet. Once claimed, Plus is read again by
/// whoever shows it: the model knows nothing of Plus.
@MainActor
@Observable
public final class ClaimModel {
  private let store: Store<ClaimMachine>

  public var state: ClaimMachine.State { store.state }

  public init(client: WebClaimClient) {
    store = Store<ClaimMachine>(initial: .initial) { output in
      switch output {
      case .check:
        do throws(TransportError) {
          return .checked(open: try await client.isOpen())
        } catch {
          return .checkFailed
        }
      case .claim(let code):
        do throws(TransportError) {
          return .claimed(try await client.claim(WebClaimRequest(code: code)))
        } catch {
          return .refused(ClaimFailure(error))
        }
      }
    }
  }

  public func send(_ event: ClaimMachine.Event) {
    store.send(event)
  }

  public func settled() async {
    await store.settled()
  }
}
