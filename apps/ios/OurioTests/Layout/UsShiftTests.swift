import BilletKit
import FeatureUs
import Foundation
import Persistence
import SwiftUI
import Synchronization
import Testing
import Transport
import Wire
@testable import Billet

/// The Us tab doesn't move once it opens (docs/design-system.md, rule 20): the couple quiz's and tier lists'
/// cards are there from the first frame at the height they keep, so when the server answers, the cards that were
/// already drawn stay where they were. The server here answers only when a test lets it.
@MainActor @Suite(.serialized) struct UsShiftTests {
    nonisolated enum Screen: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case iPhone, se

        var testDescription: String { rawValue }

        @MainActor var phone: HostedLayout.Phone {
            switch self {
            case .iPhone: .iPhone
            case .se: .se
            }
        }
    }

    /// Where the pair stands when the server answers.
    nonisolated enum Answer: Sendable {
        /// Answered here; the partner hasn't yet.
        case partnerPending
        case bothDone
        /// The quiz is open, tier lists are closed to this phone.
        case moduleOff
    }

    /// The cards that are on the tab in every state, by the identifier or the label they are found by.
    private static let steadyCards = ["usStreak", "Dates", "quizCard", "Games"]
    /// A frame that moved by less than this is the same frame: layout rounds to pixels.
    private static let tolerance: CGFloat = 1

    @Test(arguments: Screen.allCases)
    func nothingMovesWhenTheFirstAnswerArrives(screen: Screen) async throws {
        let tab = try UsTab(answer: .partnerPending, memory: [:], phone: screen.phone)
        let loading = try tab.frames(Self.steadyCards + ["tiersCard"])
        #expect(tab.label("quizCard") == "Couple quiz, loading", "the quiz card waits as a placeholder")

        await tab.answer()

        let answered = try tab.frames(Self.steadyCards + ["tiersCard"])
        Self.expectSame(loading, answered, "loading → partner pending")
        #expect(tab.label("quizCard")?.contains("Waiting for") == true, "the quiz card has its words")
    }

    @Test(arguments: Screen.allCases)
    func lastLaunchsWordsHoldTheCardsPlaceUntilTheServerAnswers(screen: Screen) async throws {
        let memory = [
            "usCard.quiz": CardRecall.shown(CardWords(status: "Waiting for Sam's answers.", step: "See my answers")),
            "usCard.tier-lists": .shown(CardWords(status: "Waiting for Sam's list.", step: "See my list")),
        ]
        let tab = try UsTab(answer: .bothDone, memory: memory, phone: screen.phone)
        let remembered = try tab.frames(Self.steadyCards + ["tiersCard"])
        #expect(tab.label("quizCard") == "Couple quiz, Waiting for Sam's answers.", "last launch's words show")

        await tab.answer()

        let answered = try tab.frames(Self.steadyCards + ["tiersCard"])
        Self.expectSame(remembered, answered, "remembered → both done")
        #expect(tab.label("quizCard")?.contains("Waiting for") == false, "the card took the server's words")
    }

    @Test(arguments: Screen.allCases)
    func aModuleClosedLastLaunchIsLeftOutFromTheFirstFrame(screen: Screen) async throws {
        let tab = try UsTab(answer: .moduleOff, memory: ["usCard.tier-lists": .hidden], phone: screen.phone)
        #expect(tab.layout.element(id: "tiersCard") == nil, "no tier lists card while loading")
        let loading = try tab.frames(Self.steadyCards)

        await tab.answer()

        #expect(tab.layout.element(id: "tiersCard") == nil, "still none once the server said so")
        Self.expectSame(loading, try tab.frames(Self.steadyCards), "loading → module off")
    }

    /// The states the server can answer with all give the cards the same frames, so moving from one to another
    /// on a later visit doesn't move the tab either.
    @Test(arguments: Screen.allCases)
    func everyAnswerLaysTheCardsOutAlike(screen: Screen) async throws {
        var seen: [CGRect] = []
        for answer in [Answer.partnerPending, .bothDone] {
            let tab = try UsTab(answer: answer, memory: [:], phone: screen.phone)
            await tab.answer()
            let frames = try tab.frames(Self.steadyCards + ["tiersCard"])
            let ordered = (Self.steadyCards + ["tiersCard"]).compactMap { frames[$0] }
            if seen.isEmpty {
                seen = ordered
            } else {
                for (before, after) in zip(seen, ordered) {
                    #expect(Self.same(before, after), "\(answer): \(before) became \(after)")
                }
            }
        }
    }

    private static func expectSame(_ before: [String: CGRect], _ after: [String: CGRect], _ step: String) {
        for (card, frame) in before {
            guard let moved = after[card] else {
                Issue.record("\(step): \(card) is gone")
                continue
            }
            #expect(same(frame, moved), "\(step): \(card) moved from \(frame) to \(moved)")
        }
    }

    private static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}

/// The Us tab in a window, its quiz and tier lists asking a server that holds its answers until `answer()`.
@MainActor
private final class UsTab {
    let layout: HostedLayout
    private let gate: Gate
    private let session: ServerSession
    private let state: HomeState
    private let suite: String

    init(answer: UsShiftTests.Answer, memory: [String: CardRecall], phone: HostedLayout.Phone) throws {
        UserDefaults.standard.set(true, forKey: "uitestStill")
        suite = "UsShiftTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        for (key, recall) in memory {
            CardMemory.stored(in: defaults, key: key).save(recall)
        }
        let gate = Gate()
        self.gate = gate
        state = HomeState(stores: .live(events: .none, directory: scratchFolder()))
        session = ServerSession(backend: Self.backend(answer, gate: gate), defaults: defaults)
        // A window without a scene never runs the tab's `.task`, which asks the server: asked here instead.
        session.quiz(events: state.events).send(.appeared)
        for module in session.modules(events: state.events) { module.appeared() }
        layout = HostedLayout(UsView(state: state).environment(session), phone: phone)
        layout.settle(1)
        // A busy runner lays the tab out over a few turns: wait for every card the tests measure, not only the quiz.
        for _ in 0..<8 where layout.element(id: "quizCard") == nil || layout.element(id: "usStreak") == nil {
            layout.settle(0.5)
        }
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    func answer() async {
        gate.release()
        await session.quiz(events: state.events).settled()
        // Tier lists' model has no `settled` the app can reach; its answer lands within a few run loop turns.
        layout.settle(1)
    }

    func label(_ id: String) -> String? { layout.element(id: id)?.label }

    /// Each card's frame, by its identifier or, for the tiles and headers that have none, its label's start.
    func frames(_ cards: [String]) throws -> [String: CGRect] {
        let elements = layout.elements()
        var found: [String: CGRect] = [:]
        for card in cards {
            let element = elements.first { $0.identifier == card }
                ?? elements.first { $0.label == card || $0.label.hasPrefix("\(card),") }
            found[card] = try #require(element, "no \(card) on the tab").frame
        }
        return found
    }

    private static func backend(_ answer: UsShiftTests.Answer, gate: Gate) -> Backend {
        let record = Mutex(AccountRecord(userID: "u1", deviceID: "d1", expiresAt: .max, isPaired: true))
        let accounts = AccountStore(
            load: { () throws(PersistenceError) in ("token", record.withLock { $0 }) },
            save: { (_, new) throws(PersistenceError) in record.withLock { $0 = new } },
            setPaired: { (_, _) throws(PersistenceError) in },
            clear: { () throws(PersistenceError) in })
        var backend = Backend(
            baseURL: URL(string: "https://api.example.dev")!, api: .offline, accounts: accounts,
            keys: AccountKeyStore(loadOrCreate: { () throws(PersistenceError) in "key" },
                                  clear: { () throws(PersistenceError) in }))
        backend.quiz = ServerAnswers.quiz(done: answer == .bothDone, gate: gate)
        backend.modules = ModuleHTTP(http: ServerAnswers.tiers(answer, gate: gate), token: { "token" })
        return backend
    }
}

/// Holds the server's answers until the test releases them.
private nonisolated final class Gate: Sendable {
    private let released = Mutex(false)
    private static let poll = Duration.milliseconds(20)

    func release() { released.withLock { $0 = true } }

    func wait() async {
        while !released.withLock({ $0 }) {
            try? await Task.sleep(for: Self.poll)
        }
    }
}

/// What the quiz and tier lists routes answer, in the server's words.
private nonisolated enum ServerAnswers {
    static let question = QuizQuestion(
        id: "tidy", topic: "home", question: "How tidy should home be on a normal day?",
        kind: .scale(low: "Lived in", high: "Spotless", points: 5))
    static let quiz = PairQuiz(slug: "couples", version: 1, title: "Couple quiz", questions: [question])

    static func quiz(done: Bool, gate: Gate) -> QuizClient {
        let partner: QuizProgress = done ? .answered : .none
        let catalog = QuizCatalogResponse(
            packs: [
                QuizPackEntry(
                    slug: quiz.slug, version: quiz.version, title: quiz.title, line: "One question each.",
                    questions: 1, access: .free, mine: .answered, partner: partner)
            ],
            paired: true, plus: .offered)
        let pack = QuizPackResponse(
            quiz: quiz, access: .free, paired: true, plus: .offered, mine: ["tidy": .scale(value: 3)],
            partner: partner, locked: done, sideBySide: nil, reading: nil)
        return QuizClient(
            catalog: { () async throws(TransportError) in
                await gate.wait()
                return catalog
            },
            pack: { _ async throws(TransportError) in pack },
            save: { _ async throws(TransportError) in pack },
            restart: { _ async throws(TransportError) in pack },
            deleteMine: { _ async throws(TransportError) in pack })
    }

    static func tiers(_ answer: UsShiftTests.Answer, gate: Gate) -> HTTPService {
        HTTPService { _ async throws(TransportError) -> HTTPResponse in
            await gate.wait()
            switch answer {
            case .partnerPending: return HTTPResponse(status: 200, body: Data(home(current: pendingGame).utf8))
            case .bothDone: return HTTPResponse(status: 200, body: Data(home(past: finishedGame).utf8))
            case .moduleOff: return HTTPResponse(status: 404, body: Data())
            }
        }
    }

    private static let pendingGame = """
        {"id":"game-1","theme":{"ref":"dinners","title":"Dinners","emoji":"🍽️","cards":[
          {"id":"pizza","word":"Pizza","picture":{"kind":"emoji","emoji":"🍕"}},
          {"id":"ramen","word":"Ramen","picture":{"kind":"emoji","emoji":"🍜"}}]},
        "startedBy":"me","startedAt":1,"openedAt":null,"state":"ranking","free":true,
        "guessCards":["pizza"],"mine":{"ranking":{"pizza":"s","ramen":"a"},"guesses":[]},
        "partner":"none","result":null}
        """

    private static let finishedGame = """
        [{"id":"game-0","title":"Dinners","emoji":"🍽️","openedAt":1,"sameRow":2,"cards":12}]
        """

    private static func home(current: String = "null", past: String = "[]") -> String {
        """
        {"packs":[{"id":"starter","title":"Starter themes","access":"starter",
          "themes":[{"slug":"dinners","title":"Dinners","emoji":"🍽️","cards":12}]}],
         "current":\(current),"past":\(past),"paired":true,"plus":"offered","newGame":"plus"}
        """
    }
}
