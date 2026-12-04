import Testing
import Wire

@testable import QuizInterface

private let single = QuizQuestion(
  id: "evening", topic: "evenings", question: "A free evening?",
  kind: .single(options: [QuizOption(id: "in", label: "In"), QuizOption(id: "out", label: "Out")]))
private let scale = QuizQuestion(
  id: "tidy", topic: "home", question: "How tidy?",
  kind: .scale(low: "Relaxed", high: "Spotless", points: 5))
private let quiz = PairQuiz(
  slug: "couples", version: 1, title: "Couple quiz", questions: [single, scale])
private let catalog = QuizCatalogResponse(
  packs: [
    QuizPackEntry(
      slug: "couples", version: 1, title: "Couple quiz", line: "Ten questions.", questions: 2,
      access: .free, mine: .none, partner: .none)
  ],
  paired: true, plus: .offered)

private func pack(
  mine: QuizAnswers? = nil, partner: QuizProgress = .none, locked: Bool = false
) -> QuizPackResponse {
  QuizPackResponse(
    quiz: quiz, access: .free, paired: true, plus: .offered, mine: mine, partner: partner,
    locked: locked, sideBySide: nil, reading: nil)
}

private let allEvents: [QuizMachine.Event] = [
  .appeared, .loaded(catalog, pack()), .closed, .loadFailed, .startTapped, .answered(nil),
  .backTapped, .cancelTapped, .saved(pack()), .saveFailed(.unavailable), .answerAgainTapped,
  .restarted(pack()), .restartFailed(.unavailable),
]

private func name(_ event: QuizMachine.Event) -> String {
  switch event {
  case .appeared: "appeared"
  case .loaded: "loaded"
  case .closed: "closed"
  case .loadFailed: "loadFailed"
  case .startTapped: "startTapped"
  case .answered: "answered"
  case .backTapped: "backTapped"
  case .cancelTapped: "cancelTapped"
  case .saved: "saved"
  case .saveFailed: "saveFailed"
  case .answerAgainTapped: "answerAgainTapped"
  case .restarted: "restarted"
  case .restartFailed: "restartFailed"
  }
}

/// Every event whose case isn't among `accepted`, whatever it carries.
private func rejected(except accepted: [QuizMachine.Event]) -> [QuizMachine.Event] {
  let names = Set(accepted.map(name))
  return allEvents.filter { !names.contains(name($0)) }
}

@Suite struct QuizMachineTests {
  @Test func itLoadsOnAppearAndKeepsAClosedQuizHidden() {
    let (loading, out) = QuizMachine.transition(.idle, .appeared)
    #expect(loading == .loading(nil))
    #expect(out == [.load])
    #expect(QuizMachine.transition(.loading(nil), .closed).0 == .closed)
    #expect(QuizMachine.transition(.loading(nil), .loadFailed).0 == .failed)
    #expect(QuizMachine.transition(.failed, .appeared) == (.loading(nil), [.load]))
    let (loaded, _) = QuizMachine.transition(.loading(nil), .loaded(catalog, pack()))
    #expect(loaded.loaded?.phase == .notStarted)
  }

  @Test func aReloadKeepsTheCardAndAFailedOneKeepsItToo() {
    let loaded = QuizLoaded(catalog: catalog, pack: pack())
    let (reloading, out) = QuizMachine.transition(.loaded(loaded), .appeared)
    #expect(reloading == .loading(loaded))
    #expect(reloading.loaded == loaded)
    #expect(out == [.load])
    var failed = loaded
    failed.failure = .unavailable
    #expect(QuizMachine.transition(reloading, .loadFailed).0 == .loaded(failed))
  }

  @Test func answeringEveryQuestionSendsTheAnswers() {
    let start = QuizMachine.State.loaded(QuizLoaded(catalog: catalog, pack: pack()))
    let (first, _) = QuizMachine.transition(start, .startTapped)
    let (second, none) = QuizMachine.transition(first, .answered(.single(option: "out")))
    #expect(none.isEmpty)
    let (saving, out) = QuizMachine.transition(second, .answered(.scale(value: 4)))
    let answers: QuizAnswers = ["evening": .single(option: "out"), "tidy": .scale(value: 4)]
    #expect(out == [.save(SaveQuizAnswersRequest(pack: "couples", version: 1, answers: answers))])
    let (waiting, _) = QuizMachine.transition(saving, .saved(pack(mine: answers)))
    #expect(waiting.loaded?.phase == .waiting)
  }

  @Test func aSkippedQuestionIsLeftOut() {
    let start = QuizMachine.State.loaded(QuizLoaded(catalog: catalog, pack: pack()))
    let (first, _) = QuizMachine.transition(start, .startTapped)
    let (second, _) = QuizMachine.transition(first, .answered(nil))
    let (_, out) = QuizMachine.transition(second, .answered(.scale(value: 2)))
    let answers: QuizAnswers = ["tidy": .scale(value: 2)]
    #expect(out == [.save(SaveQuizAnswersRequest(pack: "couples", version: 1, answers: answers))])
  }

  @Test func backFromTheFirstQuestionLeavesTheQuestions() {
    let loaded = QuizLoaded(catalog: catalog, pack: pack())
    let (state, _) = QuizMachine.transition(.answering(loaded, QuizDraft()), .backTapped)
    #expect(state == .loaded(loaded))
    let (back, _) = QuizMachine.transition(.answering(loaded, QuizDraft(index: 1)), .backTapped)
    #expect(back == .answering(loaded, QuizDraft(index: 0)))
  }

  @Test func aFailedSaveKeepsTheAnswersOnTheLastQuestion() {
    let loaded = QuizLoaded(catalog: catalog, pack: pack())
    let draft = QuizDraft(index: 2, answers: ["tidy": .scale(value: 3)])
    let (state, out) = QuizMachine.transition(.saving(loaded, draft), .saveFailed(.unavailable))
    var failed = loaded
    failed.failure = .unavailable
    #expect(state == .answering(failed, QuizDraft(index: 1, answers: draft.answers)))
    #expect(out.isEmpty)
  }

  @Test func aStaleSaveReadsThePackAgain() {
    let loaded = QuizLoaded(catalog: catalog, pack: pack())
    let (state, out) = QuizMachine.transition(
      .saving(loaded, QuizDraft(index: 2)), .saveFailed(.stale))
    var stale = loaded
    stale.failure = .stale
    #expect(state == .loading(stale))
    #expect(out == [.load])
  }

  @Test func answeringAgainIsOnlyForLockedAnswers() {
    let open = QuizMachine.State.loaded(QuizLoaded(catalog: catalog, pack: pack()))
    #expect(QuizMachine.transition(open, .answerAgainTapped).1.isEmpty)
    let locked = QuizMachine.State.loaded(
      QuizLoaded(catalog: catalog, pack: pack(mine: [:], partner: .answered, locked: true)))
    #expect(QuizMachine.transition(locked, .startTapped).1.isEmpty)
    let (restarting, out) = QuizMachine.transition(locked, .answerAgainTapped)
    #expect(out == [.restart(pack: "couples")])
    let (fresh, _) = QuizMachine.transition(restarting, .restarted(pack(partner: .answered)))
    #expect(fresh.loaded?.phase == .partnerDone)
  }

  @Test func eachStateRejectsWhatItDoesNotHandle() {
    let loaded = QuizLoaded(catalog: catalog, pack: pack())
    let table: [(QuizMachine.State, [QuizMachine.Event])] = [
      (.idle, [.appeared]),
      (.closed, [.appeared]),
      (.failed, [.appeared]),
      (.loading(nil), [.loaded(catalog, pack()), .closed, .loadFailed]),
      (.loaded(loaded), [.appeared, .startTapped]),
      (.answering(loaded, QuizDraft()), [.answered(nil), .backTapped, .cancelTapped]),
      (.saving(loaded, QuizDraft(index: 2)), [.saved(pack()), .saveFailed(.unavailable)]),
      (.restarting(loaded), [.restarted(pack()), .restartFailed(.unavailable)]),
    ]
    for (state, accepted) in table {
      for event in rejected(except: accepted) {
        let (next, out) = QuizMachine.transition(state, event)
        #expect(next == state, "\(state) took \(event)")
        #expect(out.isEmpty, "\(state) ran something on \(event)")
      }
    }
  }
}

@Suite struct QuizChoicesTests {
  @Test func aMultiChoiceTogglesAndStopsAtItsMax() {
    let kind = QuizQuestion.Kind.multi(
      options: ["a", "b", "c"].map { QuizOption(id: $0, label: $0) }, min: 1, max: 2)
    let row: (String) -> QuizChoiceRow = { QuizChoiceRow(id: $0, label: $0) }
    var choice = QuizChoices.toggled(nil, row: row("a"), kind: kind)
    choice = QuizChoices.toggled(choice, row: row("b"), kind: kind)
    choice = QuizChoices.toggled(choice, row: row("c"), kind: kind)
    #expect(choice == .multi(options: ["a", "b"]))
    #expect(QuizChoices.isComplete(choice, kind: kind))
    choice = QuizChoices.toggled(choice, row: row("a"), kind: kind)
    choice = QuizChoices.toggled(choice, row: row("b"), kind: kind)
    #expect(choice == nil)
    #expect(!QuizChoices.isComplete(choice, kind: kind))
  }

  @Test func aScaleNamesItsEnds() {
    let labels = QuizChoices.rows(scale).map(\.label)
    #expect(labels == ["1 · Relaxed", "2", "3", "4", "5 · Spotless"])
  }

  @Test func theCardSpeaksOfThePartnerByName() {
    let line = QuizCopy.cardLine(.partnerDone, pack: pack(partner: .answered), partner: "mia")
    #expect(line == "Mia answered. Your turn.")
    #expect(QuizTopics.title("little-things") == "Little things")
    #expect(QuizTopics.title("road-trips") == "Road trips")
  }
}
