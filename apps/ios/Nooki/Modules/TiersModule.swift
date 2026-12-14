import BilletKit
import Design
import FeatureTiers
import RoomInterface
import SwiftUI
import TiersInterface
import Transport

/// Tier lists for two as an app module (docs/tier-lists.md): its card under the couple quiz, its line in the play
/// place, and its sheet. Closed to this phone, the server answers 404 and none of it shows.
@MainActor
final class TiersModule: AppModule {
    static let entry = AppModuleEntry(key: "tier-lists", events: TiersEvents.all) { http, events, memory in
        TiersModule(model: TiersModel(
            client: .live(http: http.http, token: http.token), events: events, memory: memory.card,
            drafts: memory.value("rankingDraft")))
    }

    let key = "tier-lists"
    private let model: TiersModel

    init(model: TiersModel) {
        self.model = model
    }

    func usCard(_ context: ModuleContext, open: @escaping () -> Void) -> AnyView? {
        AnyView(TiersCard(model: model, partner: partner(context), open: open, invite: context.invite))
    }

    func playLine(_ context: ModuleContext) -> ModulePlayLine? {
        guard let home = model.state.shown?.home, home.paired else { return nil }
        let text = TiersCopy.card(home, partner: partner(context))
        let theirTurn = home.current.map { $0.mine == nil && $0.startedBy == .partner } ?? false
        let news = home.current.flatMap { game in
            theirTurn ? PlayPlaceMachine.News(key: "tiers.\(game.id)", line: text.line) : nil
        }
        return ModulePlayLine(
            title: TiersCopy.title, detail: "Rank things, then see both lists side by side",
            symbol: "list.number", tint: .honey, going: home.current == nil ? nil : text.line, news: news)
    }

    func sheet(_ context: ModuleContext) -> AnyView {
        AnyView(TiersSheet(model: model, partner: context.partner, plusSheet: context.plusSheet))
    }

    func appeared() {
        model.send(.appeared)
    }

    func opened() {
        model.send(.opened)
    }

    func closed() {
        model.send(.dismissed)
    }

    private func partner(_ context: ModuleContext) -> String {
        context.partner ?? TiersCopy.fallbackPartner
    }
}
