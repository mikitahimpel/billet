import Payments
import Testing
import Wire

@testable import FeatureShop

@MainActor
@Suite struct PlusPurchaseEventTests {
  private func event(_ result: Result<SubscribeResult, PaymentsError>) -> ClientEvent {
    PlusModel.purchaseEvent(result, plan: "yearly")
  }

  @Test func aPurchaseTheStoreTookIsCompleted() {
    #expect(event(.success(.subscribed)) == ClientEvent(.purchaseCompleted, detail: "yearly"))
    #expect(event(.success(.awaitingServer)) == ClientEvent(.purchaseCompleted, detail: "yearly"))
  }

  @Test func eachFailureNamesItsKind() {
    #expect(event(.success(.cancelled)) == ClientEvent(.purchaseFailed, detail: "cancelled"))
    #expect(event(.success(.pending)) == ClientEvent(.purchaseFailed, detail: "pending"))
    #expect(event(.failure(.rejected)) == ClientEvent(.purchaseFailed, detail: "unverified"))
    #expect(
      event(.failure(.subscriptionTaken)) == ClientEvent(.purchaseFailed, detail: "unverified"))
    #expect(event(.failure(.unavailable)) == ClientEvent(.purchaseFailed, detail: "failed"))
    #expect(event(.failure(.failed("x"))) == ClientEvent(.purchaseFailed, detail: "failed"))
  }
}
