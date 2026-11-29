import Foundation
import Payments
import StoreKit
import Synchronization

/// A transaction is finished only after the server has credited it, so a crash in between leaves
/// it unfinished and it is sent again. Refunds reach the server from Apple, not from the device.
public final class StoreKitPayments: Payments {
  private struct State {
    var subscribers: [UUID: AsyncStream<PaymentsUpdate>.Continuation] = [:]
    var listener: Task<Void, Never>?
  }

  private let catalog: StampPackCatalog
  private let plusCatalog: PlusCatalog
  private let server: PaymentsServer
  private let state = Mutex(State())

  public init(
    catalog: StampPackCatalog = .standard, plusCatalog: PlusCatalog = .standard,
    server: PaymentsServer
  ) {
    self.catalog = catalog
    self.plusCatalog = plusCatalog
    self.server = server
  }

  deinit {
    state.withLock { $0.listener?.cancel() }
  }

  /// Call once at launch, so purchases approved or finished elsewhere are credited.
  public func start() {
    state.withLock { state in
      guard state.listener == nil else { return }
      state.listener = Task.detached { [weak self] in
        for await result in Transaction.updates {
          await self?.handle(update: result)
        }
      }
    }
  }

  public func products() async throws(PaymentsError) -> [StampPack] {
    let products: [Product]
    do {
      products = try await Product.products(for: catalog.productIDs)
    } catch {
      throw .unavailable
    }
    return catalog.packs.compactMap { definition in
      guard let product = products.first(where: { $0.id == definition.id }) else { return nil }
      return StampPack(
        id: product.id, stamps: definition.stamps, displayName: product.displayName,
        description: product.description, displayPrice: product.displayPrice)
    }
  }

  public func purchase(_ pack: StampPack) async throws(PaymentsError) -> PurchaseResult {
    guard catalog.definition(pack.id) != nil else { throw .unknownProduct(pack.id) }
    guard AppStore.canMakePayments else { throw .notAllowed }
    let product: Product
    let result: Product.PurchaseResult
    do {
      guard let found = try await Product.products(for: [pack.id]).first else {
        throw PaymentsError.unknownProduct(pack.id)
      }
      product = found
      result = try await product.purchase()
    } catch let error as PaymentsError {
      throw error
    } catch StoreKitError.userCancelled {
      return .cancelled
    } catch {
      throw Self.mapped(error)
    }
    switch result {
    case .success(let verification):
      // Apple has charged by now, so a server that can't be reached is not a failed purchase: the
      // transaction stays unfinished and is sent again.
      do throws(PaymentsError) {
        return .purchased(try await credit(verification))
      } catch {
        return .awaitingCredit
      }
    case .userCancelled:
      return .cancelled
    case .pending:
      return .pending
    @unknown default:
      throw .failed("The App Store answered a purchase result this build does not know.")
    }
  }

  public func restore() async throws(PaymentsError) -> StampLedger {
    await settleUnfinished()
    return try await server.ledger()
  }

  public func settleUnfinished() async {
    for await result in Transaction.unfinished {
      await handle(update: result)
    }
  }

  public func updates() -> AsyncStream<PaymentsUpdate> {
    let (stream, continuation) = AsyncStream<PaymentsUpdate>.makeStream()
    let id = UUID()
    state.withLock { $0.subscribers[id] = continuation }
    continuation.onTermination = { [weak self] _ in
      _ = self?.state.withLock { $0.subscribers.removeValue(forKey: id) }
    }
    return stream
  }

  public func plusOffers() async throws(PaymentsError) -> [PlusOffer] {
    let products: [Product]
    do {
      products = try await Product.products(for: plusCatalog.productIDs)
    } catch {
      throw .unavailable
    }
    var offers: [PlusOffer] = []
    for definition in plusCatalog.plans {
      guard let product = products.first(where: { $0.id == definition.id }) else { continue }
      offers.append(
        PlusOffer(
          id: product.id, plan: definition.plan, displayName: product.displayName,
          displayPrice: product.displayPrice, trialDays: await Self.freeTrialDays(of: product)))
    }
    return offers
  }

  /// The free trial StoreKit would give this Apple Account, in days; 0 when the product has none
  /// or the account had an introductory offer in the group already.
  private static func freeTrialDays(of product: Product) async -> Int {
    guard let subscription = product.subscription,
      let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
      await subscription.isEligibleForIntroOffer
    else { return 0 }
    let unit =
      switch offer.period.unit {
      case .day: 1
      case .week: 7
      case .month: 30
      case .year: 365
      @unknown default: 0
      }
    return unit * offer.period.value
  }

  public func subscribe(_ offer: PlusOffer) async throws(PaymentsError) -> SubscribeResult {
    guard plusCatalog.definition(offer.id) != nil else { throw .unknownProduct(offer.id) }
    guard AppStore.canMakePayments else { throw .notAllowed }
    let result: Product.PurchaseResult
    do {
      guard let product = try await Product.products(for: [offer.id]).first else {
        throw PaymentsError.unknownProduct(offer.id)
      }
      result = try await product.purchase()
    } catch let error as PaymentsError {
      throw error
    } catch StoreKitError.userCancelled {
      return .cancelled
    } catch {
      throw Self.mapped(error)
    }
    switch result {
    case .success(let verification):
      // Apple has charged: a server out of reach is not a failed purchase, the transaction stays
      // unfinished and is sent again. Only a subscription bound to someone else is final.
      do throws(PaymentsError) {
        try await bindPlus(verification)
        return .subscribed
      } catch .subscriptionTaken {
        throw .subscriptionTaken
      } catch {
        return .awaitingServer
      }
    case .userCancelled:
      return .cancelled
    case .pending:
      return .pending
    @unknown default:
      throw .failed("The App Store answered a purchase result this build does not know.")
    }
  }

  public func restorePlus() async throws(PaymentsError) {
    do {
      try await AppStore.sync()
    } catch StoreKitError.userCancelled {
      return
    } catch {
      throw Self.mapped(error)
    }
    for await result in Transaction.currentEntitlements {
      guard plusCatalog.definition(result.unsafePayloadValue.productID) != nil else { continue }
      try await bindPlus(result)
    }
    publish(.plusChanged)
  }

  /// The server learns of renewals and refunds from Apple too; this only makes it sooner.
  private func bindPlus(_ result: VerificationResult<Transaction>) async throws(PaymentsError) {
    if case .unverified = result { throw .rejected }
    let transaction = result.unsafePayloadValue
    let renewal = await renewalInfo(of: transaction)
    do throws(PaymentsError) {
      try await server.subscribe(result.jwsRepresentation, renewal)
    } catch .subscriptionTaken {
      // Another Ourio account keeps it; sending it again would never change that.
      await transaction.finish()
      throw .subscriptionTaken
    }
    await transaction.finish()
  }

  private func renewalInfo(of transaction: Transaction) async -> String? {
    guard let group = transaction.subscriptionGroupID,
      let statuses = try? await Product.SubscriptionInfo.status(for: group)
    else { return nil }
    return statuses.first { status in
      status.transaction.unsafePayloadValue.originalID == transaction.originalID
    }?.renewalInfo.jwsRepresentation
  }

  private func handle(update result: VerificationResult<Transaction>) async {
    let transaction = result.unsafePayloadValue
    if plusCatalog.definition(transaction.productID) != nil {
      if transaction.revocationDate != nil {
        await transaction.finish()
      } else {
        do throws(PaymentsError) { try await bindPlus(result) } catch { return }
      }
      return publish(.plusChanged)
    }
    guard catalog.definition(transaction.productID) != nil else { return }
    if transaction.revocationDate != nil {
      // The server learns of a refund from Apple; the device only follows its ledger.
      await transaction.finish()
      if let ledger = try? await server.ledger() { publish(.ledgerChanged(ledger)) }
      return
    }
    if let credit = try? await credit(result) { publish(.credited(credit)) }
  }

  /// The device's own verification is not trusted for money; the server checks the signature.
  private func credit(_ result: VerificationResult<Transaction>) async throws(PaymentsError)
    -> StampCredit
  {
    let transaction = result.unsafePayloadValue
    if case .unverified = result {
      // Apple's signature does not check out on the device: the server would refuse it too.
      throw .rejected
    }
    let answer = try await server.verify(result.jwsRepresentation)
    await transaction.finish()
    return answer.credit
  }

  private func publish(_ update: PaymentsUpdate) {
    for continuation in state.withLock({ Array($0.subscribers.values) }) {
      continuation.yield(update)
    }
  }

  private static func mapped(_ error: any Error) -> PaymentsError {
    if let error = error as? StoreKitError {
      switch error {
      case .userCancelled: return .failed("cancelled")
      case .networkError: return .unavailable
      case .notAvailableInStorefront, .notEntitled: return .notAllowed
      // Newer SDKs add cases; they all fail with the error's description.
      default: return .failed(String(describing: error))
      }
    }
    if let error = error as? Product.PurchaseError {
      switch error {
      case .purchaseNotAllowed: return .notAllowed
      case .productUnavailable: return .unavailable
      case .invalidQuantity, .ineligibleForOffer, .invalidOfferIdentifier, .invalidOfferPrice,
        .invalidOfferSignature, .missingOfferParameters:
        return .failed(String(describing: error))
      default: return .failed(String(describing: error))
      }
    }
    return .failed(String(describing: error))
  }
}
