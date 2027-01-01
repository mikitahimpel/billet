import Foundation
import Observation
import ProfileInterface
import ShopInterface
import Transport
import Wire

/// What the cat does when the couple buys it a treat or opens the Shop.
public protocol CatTending: AnyObject {
  func fed()
  func notice()
}

/// The Shop's store around `ShopMachine` (FeatureShop), with the wallet file, the cat and the day's prices.
/// Only the server changes coins: every buy, treat, gift, bonus and earn is a request to it, and the balance
/// shown is its last answer less the buys not sent yet.
@Observable
public final class ShopModel: CoinsBalanceProviding, CoinEarning, TreatBuying {
  public nonisolated static let treatPrice = ShopMachine.treatPrice
  /// Tries of one request while the network is down, the first included.
  nonisolated static let attempts = 3

  typealias GiftOutcome = ShopInterface.GiftOutcome

  @ObservationIgnored let wallet: WalletStore
  @ObservationIgnored private let couple: CoupleStore
  @ObservationIgnored private let catName: () -> String
  @ObservationIgnored private let events: EventReporter
  /// The day's deals and prices are read against it.
  @ObservationIgnored private let now: () -> Date
  /// Nil until this phone follows a pair on the server, and with it nothing can be bought or earned.
  @ObservationIgnored private var sync: ShopClient?
  @ObservationIgnored var undoWindow: Duration = .seconds(Purchase.undoWindow)
  @ObservationIgnored var retryDelay: Duration = .seconds(2)
  @ObservationIgnored private var store: ShopStore!
  /// Where the pair stood its pieces, as the room last said; nil until it has said, or from a server without it.
  public private(set) var serverLayout: [RoomPlacement]?
  /// The room's own furniture the pair put away, as the room last said.
  public private(set) var serverStowed: [RoomItemId]?
  /// Rooms the wallet file has let go of, so leaving one can wait for it.
  private var left = 0

  public init(
    wallet: WalletStore, couple: CoupleStore, care: any CatTending, events: EventReporter = .none,
    now: @escaping () -> Date = { .now }, catName: @escaping () -> String
  ) {
    self.wallet = wallet
    self.now = now
    self.couple = couple
    self.catName = catName
    self.events = events
    store = .shop(
      ShopServices(
        // The store's outputs outlive this model (Store never cancels them): once it is freed, a
        // request still on its way sends nothing new and waits for nothing.
        client: { [weak self] in self?.sync },
        undoWindow: { [weak self] in self?.undoWindow ?? .zero },
        retryDelay: { [weak self] in self?.retryDelay ?? .zero },
        attempts: Self.attempts,
        // Outputs finish in any order: an answer that lands after the pair ended stays out of the wallet.
        mirror: { [weak self] in
          guard self?.isSynced == true else { return }
          self?.serverLayout = $0.layout
          self?.serverStowed = $0.stowed
          wallet.mirror(coins: $0.balance, owned: $0.owned, wishlist: $0.wishlist)
        },
        mirrorBalance: { [weak self] in
          guard self?.isSynced == true else { return }
          wallet.mirror(balance: $0)
        },
        mirrorWish: { itemID, wished in
          wallet.update {
            if wished {
              _ = $0.wishlist.insert(itemID)
            } else {
              _ = $0.wishlist.remove(itemID)
            }
          }
        },
        markGifted: { added in wallet.update { $0.gifted.formUnion(added) } },
        leaveWallet: { [weak self] in
          wallet.leaveSync()
          self?.left += 1
        },
        catFed: { care.fed() },
        catNoticed: { care.notice() }))
  }

  var state: ShopMachine.State { store.state }

  private var open: ShopMachine.PairShop? {
    if case .open(let shop) = store.state { shop } else { nil }
  }

  /// Buys shown on this phone that the server hasn't charged yet.
  var pending: [Purchase] { open?.pending ?? [] }
  /// The latest buy: the purchase moment plays for it and offers Undo for a few seconds.
  public var lastPurchase: Purchase? {
    if case .placed(let purchase) = open?.moment { purchase } else { nil }
  }
  /// The latest buy the server didn't take; the purchase moment says so.
  var refused: Purchase? {
    switch store.state {
    case .offline(let refused, _): refused
    case .open(let shop): if case .refused(let purchase) = shop.moment { purchase } else { nil }
    }
  }
  /// The pair's local day it last opened the gift on, as the server said.
  var giftDay: String? { open?.giftDay }
  var bonuses: Set<String> { open?.bonuses ?? [] }
  /// The inks on sale, the free one first: the server's catalog once it has answered.
  public var inks: [PaletteInk] {
    let listed = open?.inks.compactMap(PaletteInk.init) ?? []
    return listed.isEmpty ? PaletteInk.bundled : listed
  }
  /// Newest first.
  var history: [CoinEntry] { open?.history ?? [] }
  var historyLoading: Bool {
    guard case .loading = open?.historyLoad else { return false }
    return true
  }
  /// The Coins sheet, open when set: from the header's coins, or for a buy the balance doesn't cover.
  public var coinsAsk: CoinsAsk? {
    get {
      switch store.state {
      case .offline(_, let ask): ask
      case .open(let shop): shop.ask
      }
    }
    set {
      if let ask = newValue {
        store.send(.coinsAsked(ask))
      } else {
        store.send(.coinsSheetClosed)
      }
    }
  }

  public var isSynced: Bool { open != nil }
  /// Offline, the wallet file's last mirror of the room.
  public var coins: Int { open?.coins ?? max(0, wallet.wallet.coins) }
  /// Signed: below 0 after an App Store refund took back coins already spent.
  public var balance: Int { open?.balance ?? wallet.wallet.coins }
  /// What earning must cover before anything can be bought again; 0 unless a refund left the pair short.
  public var debt: Int { max(0, -balance) }
  /// Coins still missing for `price`, counting a debt.
  public func shortBy(_ price: Int) -> Int { max(0, price - balance) }
  public var owned: Set<String> { open?.owned ?? wallet.wallet.owned }
  var wishlist: Set<String> { open?.wishlist ?? wallet.wallet.wishlist }
  var gifted: Set<String> { wallet.wallet.gifted.union(open?.giftedPending ?? []) }
  /// One of the two has given the other a piece at least once.
  public var hasGifted: Bool { !gifted.isEmpty }

  /// The same on both partners' phones and on the server.
  public var offers: ShopOffers {
    ShopOffers(
      pairSeed: couple.couple.pair?.pairID
        ?? couple.couple.partners.sorted().joined(separator: "+"),
      cat: catName())
  }

  /// Today's price: the deal price when the item is one of today's deals, as the server charges it.
  func price(of item: ShopItem) -> Int { price(of: item, on: now()) }

  func price(of item: ShopItem, on date: Date) -> Int {
    let offers = offers
    let key = "\(offers.pairSeed)|\(offers.dayKey(date))"
    let deals: [DailyDeal]
    if let cached = dealsByDay, cached.key == key {
      deals = cached.deals
    } else {
      deals = offers.deals(on: date)
      dealsByDay = (key, deals)
    }
    return deals.first { $0.itemID == item.id }?.price(of: item) ?? item.price
  }

  /// The day's deals for the pair, drawn once: every price on the Shop asks for them, several times a card.
  @ObservationIgnored private var dealsByDay: (key: String, deals: [DailyDeal])?

  // MARK: Buying

  /// At the set price: the featured set or a bundle.
  @discardableResult
  public func buy(_ set: some PieceSet) -> Bool {
    guard let quote = offers.price(of: set, owned: owned) else { return false }
    return place(
      ShopOrder(
        offer: .set(PieceSetId(set.id)), itemIDs: set.itemIDs, cost: quote.price, title: set.name))
  }

  /// Gifts arrive wrapped and the partner unwraps them.
  @discardableResult
  public func buy(_ item: ShopItem, asGift: Bool = false) -> Bool {
    place(
      ShopOrder(
        offer: .item(RoomItemId(item.id)), itemIDs: [item.id], cost: price(of: item),
        title: item.name,
        asGift: asGift))
  }

  @discardableResult
  public func buy(_ ink: PaletteInk) -> Bool {
    guard !ink.isOwned(owned) else { return false }
    return place(
      ShopOrder(
        offer: .ink(ink.wireID), itemIDs: [ink.id], cost: ink.price, title: "\(ink.name) ink",
        kind: .ink))
  }

  /// A stamp or seal for notes, for the pair and for good.
  @discardableResult
  public func buy(_ postage: NotePostage) -> Bool {
    guard !postage.isOwned(owned) else { return false }
    return place(
      ShopOrder(
        offer: .postage(postage.wireID), itemIDs: [postage.id], cost: postage.price,
        title: postage.name,
        kind: .postage))
  }

  /// A kitchen appliance (`docs/kitchen-cooking.md`), for the pair and for good. `id` is its wire id.
  @discardableResult
  public func buyAppliance(_ id: String, title: String, price: Int) -> Bool {
    guard !owned.contains(ShopOrder.applianceID(id)) else { return false }
    return place(Self.applianceOrder(id, title: title, price: price))
  }

  static func applianceOrder(_ id: String, title: String, price: Int) -> ShopOrder {
    ShopOrder(
      offer: .appliance(ApplianceId(id)), itemIDs: [ShopOrder.applianceID(id)], cost: price,
      title: title, kind: .appliance)
  }

  /// Takes a buy back within its Undo window, before the server hears of it.
  @discardableResult
  func undo(_ purchase: Purchase, at now: Date = .now) -> Bool {
    guard purchase.canUndo(at: now) else { return false }
    store.send(.undoTapped(purchase.id))
    let undone = !pending.contains { $0.id == purchase.id }
    if undone, case (_, let id)? = purchase.boughtEvent {
      events(.shopPurchaseUndone, detail: id, value: purchase.cost)
    }
    return undone
  }

  /// Opens the Coins sheet: just the coins, or for a buy that needs `missing` more, which it can finish after.
  public func askForCoins(missing: Int = 0, then retry: CoinsAsk.Retry? = nil) {
    store.send(.coinsAsked(CoinsAsk(missing: max(0, missing), retry: retry)))
  }

  /// Buys again what the balance didn't cover, once it does. False while it still doesn't, or if it's owned now.
  @discardableResult
  func finish(_ retry: CoinsAsk.Retry) -> Bool {
    retry.kind == .treat ? treat() : place(retry)
  }

  /// A treat: Mochi eats it at once and the server is asked for it at once, as it has no Undo.
  public func treat() -> Bool {
    let before = Set(pending.map(\.id))
    store.send(.treatTapped(id: UUID(), at: .now))
    return pending.contains { !before.contains($0.id) }
  }

  /// True when the buy was placed; false when the Coins sheet opened for it, or it was refused.
  private func place(_ order: ShopOrder) -> Bool {
    // Offline the machine has no owned set; a piece owned already is nothing to buy, not a refusal.
    if open == nil, order.itemIDs.allSatisfy(owned.contains) { return false }
    let before = Set(pending.map(\.id))
    store.send(.buyTapped(order, id: UUID(), at: .now))
    guard let placed = pending.first(where: { !before.contains($0.id) }) else { return false }
    if case (let name, let id)? = placed.boughtEvent {
      events(name, detail: id, value: placed.cost)
    }
    return true
  }

  // MARK: Looking

  public func opened() { events(.shopOpened) }

  func viewed(_ item: ShopItem) {
    if let id = ClientEvent.detail(from: item.id) { events(.shopItemViewed, detail: id) }
  }

  /// A bundle's id, or a deal's item.
  func offerViewed(_ id: String) {
    if let id = ClientEvent.detail(from: id) { events(.shopOfferViewed, detail: id) }
  }

  func toggleWish(_ item: ShopItem) {
    store.send(.wishToggled(itemID: item.id, wished: !wishlist.contains(item.id)))
  }

  // MARK: Gift and collections

  func canClaimGift(on date: Date = .now) -> Bool { isSynced && giftDay != Self.localDay(date) }

  /// Opens the day's gift on the server. `taken` when it was open already (the server's 409 GiftTaken, or a refusal
  /// after which the room shows it open); nil when it couldn't be asked.
  func openGift(at date: Date = .now) async -> GiftOutcome? {
    guard canClaimGift(on: date) else { return nil }
    store.send(.giftTapped(day: Self.localDay(date)))
    await until {
      switch self.open?.gift {
      case .opening, .checking: false
      case .idle, .opened, .taken, .failed, nil: true
      }
    }
    defer { store.send(.giftShown) }
    switch open?.gift {
    case .opened(let reward):
      switch reward {
      case .coins(let coins): events(.shopDailyGiftClaimed, detail: "coins", value: coins)
      case .item(let item):
        if let id = ClientEvent.detail(from: item) { events(.shopDailyGiftClaimed, detail: id) }
      }
      return .opened(reward)
    case .taken: return .taken
    case .idle, .opening, .checking, .failed, nil: return nil
    }
  }

  /// The bonus waits until every piece is owned, and is collected once.
  func canClaimBonus(_ collection: ShopCollection) -> Bool {
    isSynced && collection.isComplete(owned) && !bonuses.contains(collection.id)
  }

  /// Collects the bonus on the server. A refusal reads the room again; one already paid (409 BonusTaken, the
  /// partner was quicker) shows as collected.
  func claimBonus(_ collection: ShopCollection) async -> Bool {
    guard canClaimBonus(collection) else { return false }
    store.send(.bonusTapped(collection: collection.id, itemIDs: collection.itemIDs))
    await until {
      switch self.open?.bonus {
      case .claiming, .refusing: false
      case .idle, .claimed, .refused, nil: true
      }
    }
    defer { store.send(.bonusShown) }
    if case .claimed = open?.bonus { return true }
    return false
  }

  // MARK: Earning

  /// Asks the server to pay for something the couple did. The event names what it was, so a retry, or the same
  /// thing again, is paid once; the balance shown is the server's answer.
  public func earn(_ event: EarnEvent) {
    store.send(.earnAsked(event))
  }

  /// Reads the latest wallet entries, paging from the oldest as the server lists them.
  public func loadHistory(limit: Int = 10) async {
    guard isSynced else { return }
    store.send(.historyAsked(limit: limit))
    await until { self.open?.historyLoad == .idle }
  }

  // MARK: Server

  /// Follows the pair's room on the server, or, with nil, forgets it.
  public func connect(_ sync: ShopClient?) async {
    self.sync = sync
    guard sync != nil else {
      guard isSynced else {
        // No room followed this launch, but the file may still hold the last pair's.
        if wallet.wallet.isSynced { wallet.leaveSync() }
        return
      }
      let leaving = left
      store.send(.disconnected)
      return await until { self.left != leaving }
    }
    let last = wallet.wallet
    store.send(
      .connected(
        last: ShopMachine.Mirror(balance: last.coins, owned: last.owned, wishlist: last.wishlist)))
    await untilRead()
  }

  public func refresh() async {
    guard isSynced else { return }
    store.send(.refreshAsked)
    await untilRead()
  }

  /// The socket's push after either partner's change; ignored unless this phone follows a room.
  public func received(_ shop: ShopResponse) {
    store.send(.pushed(shop))
  }

  private func untilRead() async {
    await until { self.open.map { $0.fetch == .idle && $0.inkLoad == .idle } ?? true }
  }

  private func until(_ done: @escaping () -> Bool) async {
    await store.until(done)
  }

  public nonisolated static func utcOffset(at date: Date) -> Int { ShopMachine.utcOffset(at: date) }

  /// `YYYY-MM-DD` on this phone's calendar, the day the server counts the gift on.
  nonisolated static func localDay(_ date: Date, calendar: Calendar = .current) -> String {
    ShopMachine.localDay(date, calendar: calendar)
  }
}

extension Purchase {
  /// The analytics name and catalogue id of this buy; nil for a treat, which counts as `CatFed`.
  var boughtEvent: (ClientEventName, String)? {
    let raw: String
    let name: ClientEventName
    switch offer {
    case .set(let set): (raw, name) = (set.rawValue, .shopBundleBought)
    case .item(let item): (raw, name) = (item.rawValue, asGift ? .shopGiftSent : .shopItemBought)
    case .ink(let ink): (raw, name) = (ink.rawValue, .shopItemBought)
    case .postage(let postage): (raw, name) = (postage.rawValue, .shopItemBought)
    case .appliance(let appliance): (raw, name) = (appliance.rawValue, .shopItemBought)
    case .treat: return nil
    }
    return ClientEvent.detail(from: raw).map { (name, $0) }
  }
}
