#if DEBUG
import BilletKit
import FeatureQuiz
import FeatureRecap
import FeatureTiers
import Foundation
import Synchronization
import SwiftUI
import Transport
import Wire

/// Opens the couple quiz's sheet on the demo's client once Home is up, when `-uitestQuiz` names a stage.
struct QuizDemoSheet: ViewModifier {
    @State private var model: QuizModel?

    func body(content: Content) -> some View {
        content
            .task {
                guard model == nil, let stage = QuizDemo.stage else { return }
                let demo = QuizModel(client: QuizDemo.client(stage: stage))
                demo.send(.appeared)
                model = demo
            }
            .sheet(isPresented: Binding(get: { model != nil }, set: { if !$0 { model = nil } })) {
                if let model {
                    QuizSheet(model: model, partner: "Sam") { AnyView(EmptyView()) }
                }
            }
    }
}

/// The couple quiz without a server, for UI tests and a walk through the screens: `-uitestQuiz <stage>` opens the
/// sheet on Home, answered in memory. Stages: `intro` (nothing answered yet) and `saved` (my answers in, the
/// partner's still to come). Compiled in Debug builds only.
nonisolated enum QuizDemo {
    static var stage: String? { UserDefaults.standard.string(forKey: "uitestQuiz") }

    static func client(stage: String) -> QuizClient {
        let mine = Mutex<QuizAnswers?>(stage == "saved" ? answered : nil)
        return QuizClient(
            catalog: { () async throws(TransportError) in catalog(mine: mine.withLock { $0 }) },
            pack: { _ async throws(TransportError) in pack(mine: mine.withLock { $0 }) },
            save: { request async throws(TransportError) in
                mine.withLock { $0 = request.answers }
                return pack(mine: request.answers)
            },
            restart: { _ async throws(TransportError) in
                mine.withLock { $0 = nil }
                return pack(mine: nil)
            },
            deleteMine: { _ async throws(TransportError) in
                mine.withLock { $0 = nil }
                return pack(mine: nil)
            })
    }

    private static let questions = [
        QuizQuestion(
            id: "evening", topic: "evenings", question: "A free evening together. What sounds best?",
            kind: .single(options: [
                QuizOption(id: "in", label: "A film on the sofa"),
                QuizOption(id: "cook", label: "Cooking something new"),
                QuizOption(id: "out", label: "Dinner out"),
                QuizOption(id: "walk", label: "A long walk"),
            ])),
        QuizQuestion(
            id: "tidy", topic: "home", question: "How tidy should home be on a normal day?",
            kind: .scale(low: "Lived in", high: "Spotless", points: 5)),
        QuizQuestion(
            id: "trips", topic: "trips", question: "Pick up to two for a long weekend away.",
            kind: .multi(
                options: [
                    QuizOption(id: "sea", label: "By the sea"),
                    QuizOption(id: "city", label: "A city"),
                    QuizOption(id: "hills", label: "The hills"),
                    QuizOption(id: "home", label: "Staying home"),
                ], min: 1, max: 2)),
    ]

    private static let quiz = PairQuiz(slug: "couples", version: 1, title: "Couple quiz", questions: questions)

    private static let answered: QuizAnswers = [
        "evening": .single(option: "cook"), "tidy": .scale(value: 3), "trips": .multi(options: ["sea"]),
    ]

    private static func catalog(mine: QuizAnswers?) -> QuizCatalogResponse {
        QuizCatalogResponse(
            packs: [
                QuizPackEntry(
                    slug: quiz.slug, version: quiz.version, title: quiz.title,
                    line: "Three questions for each of you.", questions: questions.count, access: .free,
                    mine: mine == nil ? .none : .answered, partner: .none)
            ],
            paired: true, plus: .offered)
    }

    private static func pack(mine: QuizAnswers?) -> QuizPackResponse {
        QuizPackResponse(
            quiz: quiz, access: .free, paired: true, plus: .offered, mine: mine, partner: .none, locked: false,
            sideBySide: nil, reading: nil)
    }
}

/// The weekly recap without a server, for the Us tab's demo: `-uitestRecap offered` shows the week as a pair without
/// Plus sees it, `closed` as a phone Plus is not offered to, `none` no recap at all; anything else, with Plus.
/// Compiled in Debug builds only.
nonisolated enum RecapDemo {
    static let week = RecapWeek(first: "2026-12-21", last: "2026-12-27")
    static let counts = RecapCounts(
        drawings: 5, photos: 2, words: 4, games: 9, care: 14, pieces: 1, daysTogether: 5, quizzes: 1)

    static func client(plus: String) -> RecapClient {
        if plus == "none" { return .closed }
        let insights: RecapInsights =
            switch plus {
            case "offered": .offered
            case "closed": .closed
            default:
                .active(lines: [
                    .busiestEvening(weekday: 4), .topGame(game: "draw-guess", rounds: 6), .noteKind(.drawing),
                ])
            }
        let response = WeeklyRecapResponse.ready(week: week, counts: counts, insights: insights)
        return RecapClient(week: { () async throws(TransportError) in response })
    }
}

/// The Us tab's game cards without a server: with `-uitestUs paired`, the weekly recap, tier lists and the couple
/// quiz show on the demo clients, as a paired phone sees them. `-uitestUsDelay <seconds>` makes each first answer that
/// slow, as a far server is, and the cards keep what they showed for the next launch. Compiled in Debug builds only.
@MainActor
enum UsDemo {
    static let isOn = UserDefaults.standard.string(forKey: "uitestUs") == "paired"
    private static let delay = Duration.seconds(UserDefaults.standard.double(forKey: "uitestUsDelay"))
    static let quiz = QuizModel(
        client: slowed(QuizDemo.client(stage: "intro")), memory: .stored(in: .standard, key: "usDemo.quiz"))
    static let recap = RecapModel(
        client: RecapDemo.client(plus: UserDefaults.standard.string(forKey: "uitestRecap") ?? "active"),
        memory: .stored(in: .standard, key: "usDemo.recap"))
    static let modules: [any AppModule] = [
        TiersModule(model: TiersModel(
            client: slowed(TiersDemo.client(stage: "ranking")), memory: .stored(in: .standard, key: "usDemo.tiers"))),
    ]

    private static func slowed(_ client: QuizClient) -> QuizClient {
        var slow = client
        let catalog = client.catalog
        let delay = delay
        slow.catalog = { () async throws(TransportError) in
            try? await Task.sleep(for: delay)
            return try await catalog()
        }
        return slow
    }

    private static func slowed(_ client: TiersClient) -> TiersClient {
        var slow = client
        let home = client.home
        let delay = delay
        slow.home = { () async throws(TransportError) in
            try? await Task.sleep(for: delay)
            return try await home()
        }
        return slow
    }
}
#endif
