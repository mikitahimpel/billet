import Design
import FeatureShop
import Foundation
import Payments
import RoomInterface
import ShopInterface
import SwiftUI
import Testing
import WidgetBridge
import Wire
@testable import Billet

/// The Coins sheet keeps its gutter with the longest badge a pack can carry beside the longest prices the store
/// shows: no card or header reaches past the screen's edges on the smallest phone at the largest text.
@MainActor @Suite(.serialized) struct CoinsFitTests {
    nonisolated enum Screen: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case se, seLargestText = "SE, largest text"

        var testDescription: String { rawValue }

        @MainActor var phone: HostedLayout.Phone {
            switch self {
            case .se: .se
            case .seLargestText: HostedLayout.Phone.se.largestText()
            }
        }
    }

    /// The longest prices a pack has in the store's Russian, Polish and German formats.
    nonisolated static let prices = ["12 990,00 ₽", "1 299,99 zł", "1.299,99 €"]

    @Test(arguments: Screen.allCases, prices)
    func nothingReachesPastTheEdges(screen: Screen, price: String) async throws {
        UserDefaults.standard.set(true, forKey: "uitestStill")
        let model = CoinPacksModel(payments: PricedStore(price: price)) {}
        await model.load()
        // A buy the coins don't cover: the pack that covers it carries "Covers what you need".
        let tower = ShopOrder(offer: .item(RoomItemId("tower")), itemIDs: ["tower"], cost: 540, title: "Cat Tower")
        let sheet = CoinsSheet(state: SellingHost(), packs: model, ask: CoinsAsk(missing: 509, retry: tower))
        let layout = HostedLayout(sheet, phone: screen.phone)
        layout.settle(1)
        let page = try #require(layout.scrollViews.max { $0.bounds.height < $1.bounds.height }, "no page")
        #expect(page.contentSize.width <= page.bounds.width + 1,
                "the sheet is \(page.contentSize.width) wide in \(page.bounds.width)")
        let width = layout.bounds.width
        var outside: Set<String> = []
        for step in 0..<10 {
            for element in layout.elements() where element.frame.minX < -1 || element.frame.maxX > width + 1 {
                let name = element.label.isEmpty ? element.identifier : element.label
                outside.insert("\(name) \(Int(element.frame.minX))...\(Int(element.frame.maxX))")
            }
            page.setContentOffset(
                CGPoint(x: 0, y: min(page.contentSize.height - page.bounds.height, CGFloat(step + 1) * 400)),
                animated: false)
            layout.settle(0.3)
        }
        #expect(outside.isEmpty, "past the edges: \(outside.sorted())")
    }
}

/// The standard packs, every one at `price`.
nonisolated private struct PricedStore: Payments {
    let price: String

    func products() async throws(PaymentsError) -> [StampPack] {
        StampPackCatalog.standard.packs.map { definition in
            StampPack(
                id: definition.id, stamps: definition.stamps, displayName: "", description: "", displayPrice: price)
        }
    }

    func purchase(_ pack: StampPack) async throws(PaymentsError) -> PurchaseResult { .awaitingCredit }
    func restore() async throws(PaymentsError) -> StampLedger { .empty }
    func settleUnfinished() async {}
    func updates() -> AsyncStream<PaymentsUpdate> { AsyncStream { $0.finish() } }
    func plusOffers() async throws(PaymentsError) -> [PlusOffer] { [] }
    func subscribe(_ offer: PlusOffer) async throws(PaymentsError) -> SubscribeResult { .awaitingServer }
    func restorePlus() async throws(PaymentsError) {}
}

/// A pair the server sells coins to, with no coins of its own.
private final class SellingHost: ShopHost {
    private let home = HomeState(stores: .live(events: .none, directory: scratchFolder()))

    var shop: ShopModel { home.shop }
    var shopCategory: ShopCategory {
        get { home.shopCategory }
        set { home.shopCategory = newValue }
    }
    var shopFocus: ShopFocus? {
        get { home.shopFocus }
        set { home.shopFocus = newValue }
    }
    var petName: String { "Tofu" }
    var remoteFlags: RemoteFlags { RemoteFlags(assignments: ["payments": "on"]) }
    var coatAvatarName: String { CatCoat.grey.avatar }
    var storeIsMock: Bool { false }
    func isPlaced(_ itemID: String) -> Bool { false }
    func decorate(_ item: String?) {}
    func makeItemPreview() -> any ItemPreview { home.makeItemPreview() }
    func launchValue(_ key: String) -> String? { nil }
}
