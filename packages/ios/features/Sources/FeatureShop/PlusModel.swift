import BilletKit
import Foundation
import Observation
import Payments
import Transport
import Wire

/// The Plus routes on the server.
public nonisolated struct PlusClient: Sendable {
  public var read: @Sendable () async throws(TransportError) -> PlusResponse
  public var open: @Sendable (OpenParcelRequest) async throws(TransportError) -> OpenParcelResponse

  public init(
    read: @escaping @Sendable () async throws(TransportError) -> PlusResponse,
    open: @escaping @Sendable (OpenParcelRequest) async throws(TransportError) -> OpenParcelResponse
  ) {
    self.read = read
    self.open = open
  }

  public static func live(_ client: PurchasesClient) -> PlusClient {
    PlusClient(read: client.plus, open: client.openParcel)
  }
}

/// Where the Plus sheet came up, as `PaywallShown` reports it.
public enum PlusPlacement: String, Sendable {
  case home
  case settings
  case shop
  /// The couple quiz's "See Ourio Plus", under the answers side by side.
  case report
  /// A feature module's sheet, from the Us tab or the play place (docs/modules.md).
  case games
  /// A locked game's page in the chest "Play together" (docs/games-in-room.md#the-locked-page).
  case gamesChest = "games-chest"
  /// A locked kitchen recipe's or appliance's page, in the recipe book or the Shop's kitchen.
  case kitchen
  /// The weekly recap's "See Ourio Plus", under the week's counts (docs/weekly-recap.md).
  case recap
}

/// What the Shop and Settings rows show.
public nonisolated enum PlusEntry: Codable, Equatable, Sendable {
  /// Not offered to this account, or not read yet: no row at all.
  case hidden
  case offer
  case parcels(Int)
  case has
}

/// What the server last said of the pair's Plus, kept across launches so the rows and the wall
/// that depend on it are drawn at their size from the first frame (docs/design-system.md, rule 20).
public nonisolated struct PlusGlance: Codable, Equatable, Sendable {
  public var entry: PlusEntry
  public var hasPlus: Bool

  public init(entry: PlusEntry, hasPlus: Bool) {
    self.entry = entry
    self.hasPlus = hasPlus
  }
}

/// The pair's Ourio Plus: the sheet that sells it and the parcels it brings. Only the server says
/// what the pair has; a parcel's piece reaches the Shop through `applied`.
@MainActor
@Observable
public final class PlusModel {
  @ObservationIgnored private let payments: (any Payments)?
  /// A Labs build: with no store it still shows the offer, not on sale, and points to Labs.
  public let labs: Bool
  private let plusStore: Store<PlusMachine>
  private let parcelStore: Store<ParcelMachine>

  @ObservationIgnored private let events: EventReporter
  /// Buy was tapped since the sheet last came up, so closing it is no skip.
  @ObservationIgnored private var buyTappedSinceShown = false

  /// Read once: what the server said before this launch, shown until it answers again.
  @ObservationIgnored private let recalled: PlusGlance?

  public var state: PlusMachine.State { plusStore.state }
  public var parcel: ParcelMachine.State { parcelStore.state }

  /// `applied` takes the server's shop after a parcel opened. `lastKnown` keeps each answer for
  /// the next launch.
  public init(
    payments: (any Payments)?, client: PlusClient, labs: Bool = false,
    events: EventReporter = .none, lastKnown: LastKnown<PlusGlance> = .none,
    applied: @escaping @MainActor @Sendable (ShopResponse) -> Void
  ) {
    self.payments = payments
    self.labs = labs
    self.events = events
    recalled = lastKnown.load()
    let keep: @MainActor (PlusMachine.State) -> Void = { state in
      guard let glance = Self.glance(state) else { return }
      lastKnown.save(glance)
    }
    let plus = Store<PlusMachine>(initial: .initial, changed: keep) { output in
      switch output {
      case .load:
        let plus: PlusResponse
        do throws(TransportError) {
          plus = try await client.read()
        } catch {
          return .loadFailed(PlusError(error))
        }
        // A build that can't sell shows the pair's Plus, never an offer it can't keep; a Labs
        // build shows the offer as not on sale, so the sheet can be seen.
        guard let payments else {
          return switch plus.state {
          case .none, .ended: labs ? .loaded(plus, offers: []) : .loadFailed(.notOffered)
          case .active, .trial, .ending, .grace, .shared: .loaded(plus, offers: [])
          }
        }
        let offers = (try? await payments.plusOffers()) ?? []
        return .loaded(plus, offers: offers)
      case .subscribe(let offer):
        guard let payments else { return .buyFailed(.unavailable) }
        let plan = offer.plan.rawValue
        await events(.purchaseStarted, detail: plan)
        let result: Result<SubscribeResult, PaymentsError>
        do throws(PaymentsError) {
          result = .success(try await payments.subscribe(offer))
        } catch {
          result = .failure(error)
        }
        await events(Self.purchaseEvent(result, plan: plan))
        return switch result {
        case .success(.subscribed): .subscribed
        case .success(.cancelled): .cancelled
        case .success(.pending): .pending
        case .success(.awaitingServer): .awaitingServer
        case .failure(let error): .buyFailed(error)
        }
      case .restore:
        guard let payments else { return .restoreFailed(.unavailable) }
        do throws(PaymentsError) {
          try await payments.restorePlus()
          return .restored
        } catch {
          return .restoreFailed(error)
        }
      }
    }
    plusStore = plus
    parcelStore = Store(initial: .closed) { output in
      switch output {
      case .open(let parcel, let offer):
        do throws(TransportError) {
          return .opened(try await client.open(OpenParcelRequest(parcel: parcel, offer: offer)))
        } catch {
          return .openFailed(ParcelError(error))
        }
      case .apply(let answer):
        await applied(answer.shop)
        await plus.send(.updated(answer.plus))
        return nil
      case .reread:
        await plus.send(.changed)
        return nil
      }
    }
  }

  /// Until the server answers, or when it can't be reached, what it said last launch.
  public var entry: PlusEntry {
    Self.glance(state)?.entry ?? recalled?.entry ?? .hidden
  }

  /// `hasPlus` for layout only (how many slots the wall has): what the server said last launch
  /// until it answers. The perks themselves follow `hasPlus`.
  public var hasPlusLastKnown: Bool {
    Self.glance(state)?.hasPlus ?? recalled?.hasPlus ?? false
  }

  /// What the state says for good; nil while it is unread or unreachable.
  private static func glance(_ state: PlusMachine.State) -> PlusGlance? {
    switch state {
    case .idle, .loading, .unavailable: nil
    case .notOffered: PlusGlance(entry: .hidden, hasPlus: false)
    case .offered(let shelf), .buying(let shelf), .waiting(let shelf), .delivering(let shelf),
      .restoring(let shelf):
      PlusGlance(
        entry: shelf.plus.parcels.isEmpty ? .offer : .parcels(shelf.plus.parcels.count),
        hasPlus: false)
    case .mine(let plus), .partners(let plus):
      PlusGlance(
        entry: plus.parcels.isEmpty ? .has : .parcels(plus.parcels.count), hasPlus: true)
    }
  }

  /// The pair has Plus now, from either partner, a free trial included: the perks are on. Ended,
  /// what the perks made stays (a placed piece, a pinned photo); only adding more past the free
  /// limit stops.
  public var hasPlus: Bool {
    switch state {
    case .mine, .partners: true
    case .idle, .loading, .notOffered, .unavailable, .offered, .buying, .waiting, .delivering,
      .restoring:
      false
    }
  }

  public func send(_ event: PlusMachine.Event) {
    if event == .buyTapped {
      buyTappedSinceShown = true
    }
    plusStore.send(event)
  }

  /// The sheet came up from `placement`.
  public func shown(from placement: PlusPlacement) {
    buyTappedSinceShown = false
    events(.paywallShown, detail: placement.rawValue)
  }

  /// The sheet closed. Counts as skipped only when it offered Plus and no purchase was started.
  public func closed(from placement: PlusPlacement) {
    guard case .offered = state, !buyTappedSinceShown else { return }
    events(.paywallSkipped, detail: placement.rawValue)
  }

  /// A purchase the App Store took counts as done even while the server has not seen it yet.
  static func purchaseEvent(_ result: Result<SubscribeResult, PaymentsError>, plan: String)
    -> ClientEvent
  {
    let failure: PurchaseFailure
    switch result {
    case .success(.subscribed), .success(.awaitingServer):
      return ClientEvent(.purchaseCompleted, detail: plan)
    case .success(.cancelled): failure = .cancelled
    case .success(.pending): failure = .pending
    case .failure(.rejected), .failure(.subscriptionTaken): failure = .unverified
    case .failure(.notAllowed), .failure(.unavailable), .failure(.failed),
      .failure(.unknownProduct):
      failure = .failed
    }
    return ClientEvent(.purchaseFailed, detail: failure.rawValue)
  }

  public func send(_ event: ParcelMachine.Event) { parcelStore.send(event) }

  /// Reads the pair's Plus, then follows renewals and refunds for as long as the caller's task runs.
  public func follow() async {
    let updates = payments?.updates()
    if case .idle = state { plusStore.send(.changed) }
    guard let updates else { return await plusStore.settled() }
    for await update in updates {
      switch update {
      case .plusChanged: plusStore.send(.changed)
      case .credited, .ledgerChanged: break
      }
    }
  }

  /// Read again, such as when the pair changed.
  public func reload() { plusStore.send(.changed) }

  public func settled() async {
    await plusStore.settled()
    await parcelStore.settled()
  }
}
