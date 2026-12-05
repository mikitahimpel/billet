#if DEBUG
import FeatureTiers
import Foundation
import Synchronization
import SwiftUI
import TiersInterface
import Transport

/// Opens tier lists' sheet on the demo's client once Home is up, when `-uitestTiers` names a stage.
struct TiersDemoSheet: ViewModifier {
    @State private var model: TiersModel?

    func body(content: Content) -> some View {
        content
            .task {
                guard model == nil, let stage = TiersDemo.stage else { return }
                let demo = TiersModel(client: TiersDemo.client(stage: stage))
                demo.send(.appeared)
                model = demo
            }
            .sheet(isPresented: Binding(get: { model != nil }, set: { if !$0 { model = nil } })) {
                if let model {
                    TiersSheet(model: model, partner: "Sam") { AnyView(EmptyView()) }
                }
            }
    }
}

/// Tier lists without a server, for UI tests and a walk through the screens: `-uitestTiers <stage>` opens the
/// sheet on Home, answered in memory. Stages: `empty` (no game yet), `ranking` (a game to rank), `waiting` (my
/// list in) and `sideBySide` (both lists in). Compiled in Debug builds only.
nonisolated enum TiersDemo {
    static var stage: String? { UserDefaults.standard.string(forKey: "uitestTiers") }

    static func client(stage: String) -> TiersClient {
        let store = Mutex(DemoTiers(stage: stage))
        return TiersClient(
            home: { () async throws(TransportError) in
                try decode(TiersHome.self, store.withLock { $0.homeJSON })
            },
            game: { _ async throws(TransportError) in
                try decode(TierGame.self, store.withLock { $0.gameJSON })
            },
            start: { _ async throws(TransportError) in
                try decode(TierGame.self, store.withLock { $0.start() })
            },
            save: { request async throws(TransportError) in
                try decode(TierGame.self, store.withLock { $0.save(request.ranking) })
            },
            drop: { _ async throws(TransportError) in
                try decode(TiersHome.self, store.withLock { $0.drop() })
            },
            library: { () async throws(TransportError) in throw .api(.notFound) },
            saveTheme: { _ async throws(TransportError) in throw .api(.notFound) },
            deleteTheme: { _ async throws(TransportError) in throw .api(.notFound) },
            saveTogether: { _ async throws(TransportError) in throw .api(.notFound) },
            upload: { _ async throws(TransportError) in throw .api(.notFound) },
            image: { _ async throws(TransportError) in throw .api(.notFound) })
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, _ json: String)
        throws(TransportError)
        -> Value
    {
        do {
            return try JSONDecoder().decode(type, from: Data(json.utf8))
        } catch {
            throw .decoding
        }
    }
}

/// The one game the demo keeps.
nonisolated private struct DemoTiers {
    static let cards: [(id: String, word: String, emoji: String)] = [
        ("pizza", "Pizza", "🍕"), ("ramen", "Ramen", "🍜"), ("tacos", "Tacos", "🌮"),
        ("sushi", "Sushi", "🍣"),
        ("curry", "Curry", "🍛"), ("burgers", "Burgers", "🍔"), ("pasta", "Pasta", "🍝"),
        ("salad", "Salad", "🥗"),
        ("dumplings", "Dumplings", "🥟"), ("soup", "Soup", "🥣"), ("stir-fry", "Stir-fry", "🥢"),
        ("pancakes", "Breakfast for dinner", "🥞"),
    ]

    var hasGame: Bool
    var mine: String?
    var opened: Bool

    init(stage: String) {
        hasGame = stage != "empty"
        let ranked = Self.cards.enumerated().map {
            "\"\($0.element.id)\":\"\(["s", "a", "b", "c", "d"][$0.offset % 5])\""
        }
        mine =
            stage == "waiting" || stage == "sideBySide"
            ? #"{"ranking":{\#(ranked.joined(separator: ","))},"guesses":[]}"# : nil
        opened = stage == "sideBySide"
    }

    var gameJSON: String {
        let cardList = Self.cards.map {
            #"{"id":"\#($0.id)","word":"\#($0.word)","picture":{"kind":"emoji","emoji":"\#($0.emoji)"}}"#
        }
        .joined(separator: ",")
        let result = opened ? Self.result : "null"
        return """
            {"id":"game-1","theme":{"ref":"dinners","title":"Dinners","emoji":"🍽️","cards":[\(cardList)]},
            "startedBy":"me","startedAt":1,"openedAt":\(opened ? "1700000000000" : "null"),
            "state":"\(opened ? "open" : "ranking")","free":true,"guessCards":["pizza","ramen","tacos"],
            "mine":\(mine ?? "null"),"partner":"\(opened ? "done" : "none")","result":\(result)}
            """
    }

    var homeJSON: String {
        let current = hasGame && !opened ? gameJSON : "null"
        let past =
            opened
            ? #"[{"id":"game-1","title":"Dinners","emoji":"🍽️","openedAt":1700000000000,"sameRow":5,"cards":12}]"#
            : "[]"
        return """
            {"packs":[
              {"id":"starter","title":"Starter themes","access":"starter","themes":[
                {"slug":"dinners","title":"Dinners","emoji":"🍽️","cards":12},
                {"slug":"date-nights","title":"Date nights","emoji":"🕯️","cards":12},
                {"slug":"trips","title":"Trips","emoji":"🧳","cards":12}]},
              {"id":"more","title":"More themes","access":"plus","themes":[
                {"slug":"gifts","title":"Gifts","emoji":"🎁","cards":12},
                {"slug":"chores","title":"Chores","emoji":"🧺","cards":12}]}],
             "current":\(current),"past":\(past),"paired":true,"plus":"offered",
             "newGame":"\(hasGame && !opened ? "busy" : "free")"}
            """
    }

    mutating func start() -> String {
        hasGame = true
        mine = nil
        opened = false
        return gameJSON
    }

    mutating func save(_ ranking: [String: TierRow]) -> String {
        let rows = ranking.map { "\"\($0.key)\":\"\($0.value.rawValue)\"" }.joined(separator: ",")
        mine = #"{"ranking":{\#(rows)},"guesses":[]}"#
        return gameJSON
    }

    mutating func drop() -> String {
        hasGame = false
        mine = nil
        return homeJSON
    }

    static let result = """
        {"partner":{"pizza":"s","ramen":"a","tacos":"b","sushi":"a","curry":"c","burgers":"d","pasta":"b",
        "salad":"c","dumplings":"s","soup":"d","stir-fry":"b","pancakes":"a"},"sameRow":["pizza","tacos","pasta"],
        "furthest":["burgers","soup"],"myGuesses":[{"card":"pizza","guessed":"s","actual":"s","right":true}],
        "partnerGuesses":[]}
        """
}
#endif
