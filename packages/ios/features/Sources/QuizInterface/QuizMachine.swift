import BilletKit
import Foundation
import Wire

/// Why a quiz request didn't go through.
public enum QuizFailure: Error, Equatable, Sendable {
  /// Both answered meanwhile, or the pack changed: the pack is read again.
  case stale
  /// A pack after the first needs Plus.
  case needsPlus
  /// The network or the server; trying again is safe.
  case unavailable
}

/// Where this phone stands on a pack, as the card and the sheet show it.
public enum QuizPhase: Equatable, Sendable {
  case notStarted
  /// Answered here; the partner hasn't yet.
  case waiting
  /// The partner answered; this phone hasn't.
  case partnerDone
  /// Both answered: side by side, and the reading with Plus.
  case compared

  public init(_ pack: QuizPackResponse) {
    if pack.locked {
      self = .compared
    } else if pack.mine != nil {
      self = .waiting
    } else if pack.partner == .answered {
      self = .partnerDone
    } else {
      self = .notStarted
    }
  }
}

/// The catalog and the pack the Us tab shows: the first one, the free couple quiz.
public struct QuizLoaded: Equatable, Sendable {
  public var catalog: QuizCatalogResponse
  public var pack: QuizPackResponse
  /// What the last request ran into, shown until the next one.
  public var failure: QuizFailure?

  public init(
    catalog: QuizCatalogResponse, pack: QuizPackResponse, failure: QuizFailure? = nil
  ) {
    self.catalog = catalog
    self.pack = pack
    self.failure = failure
  }

  public var phase: QuizPhase { QuizPhase(pack) }
}

/// Answers given so far on the quiz pages, and the question shown.
public struct QuizDraft: Equatable, Sendable {
  public var index: Int
  public var answers: QuizAnswers

  public init(index: Int = 0, answers: QuizAnswers = [:]) {
    self.index = index
    self.answers = answers
  }
}

/// The couple quiz in the Us tab (docs/plus-pair.md). The server decides whether it shows at all:
/// until the catalog answers, nothing of it is drawn, and a 404 keeps it `closed`.
public enum QuizMachine: Machine {
  public enum State: Equatable, Sendable {
    /// Not asked yet.
    case idle
    /// Reading the quiz; what was shown before stays shown meanwhile.
    case loading(QuizLoaded?)
    /// The server keeps the quiz closed to this phone: nothing shows.
    case closed
    /// The last load failed; the card offers to try again.
    case failed
    case loaded(QuizLoaded)
    case answering(QuizLoaded, QuizDraft)
    case saving(QuizLoaded, QuizDraft)
    /// "Answer again" is out.
    case restarting(QuizLoaded)

    public static let initial = State.idle

    public var loaded: QuizLoaded? {
      switch self {
      case .loaded(let loaded), .answering(let loaded, _), .saving(let loaded, _),
        .restarting(let loaded):
        loaded
      case .loading(let shown): shown
      case .idle, .closed, .failed: nil
      }
    }
  }

  public enum Event: Equatable, Sendable {
    /// The Us tab or the sheet came up, or Plus may have changed: read the quiz again.
    case appeared
    case loaded(QuizCatalogResponse, QuizPackResponse)
    case closed
    case loadFailed
    /// Starts the questions, or changes this phone's answers while the partner hasn't answered.
    case startTapped
    /// The shown question's answer; nil skips it. The last one sends the answers.
    case answered(QuizAnswer?)
    case backTapped
    /// Leaves the questions without sending.
    case cancelTapped
    case saved(QuizPackResponse)
    case saveFailed(QuizFailure)
    case answerAgainTapped
    case restarted(QuizPackResponse)
    case restartFailed(QuizFailure)
  }

  public enum Output: Equatable, Sendable {
    case load
    case save(SaveQuizAnswersRequest)
    case restart(pack: String)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .idle, .closed, .failed:
      switch event {
      case .appeared: return (.loading(nil), [.load])
      // Rejected: nothing is shown to act on.
      case .loaded, .closed, .loadFailed, .startTapped, .answered, .backTapped, .cancelTapped,
        .saved, .saveFailed, .answerAgainTapped, .restarted, .restartFailed:
        return unchanged
      }

    case .loading(let shown):
      switch event {
      case .loaded(let catalog, let pack):
        return (.loaded(QuizLoaded(catalog: catalog, pack: pack)), [])
      case .closed: return (.closed, [])
      case .loadFailed:
        guard var shown else { return (.failed, []) }
        shown.failure = .unavailable
        return (.loaded(shown), [])
      // Rejected: one load at a time, and nothing is shown while it is out.
      case .appeared, .startTapped, .answered, .backTapped, .cancelTapped, .saved, .saveFailed,
        .answerAgainTapped, .restarted, .restartFailed:
        return unchanged
      }

    case .loaded(var loaded):
      switch event {
      case .appeared: return (.loading(loaded), [.load])
      case .startTapped:
        guard !loaded.pack.locked else { return unchanged }
        loaded.failure = nil
        return (.answering(loaded, QuizDraft(answers: loaded.pack.mine ?? [:])), [])
      case .answerAgainTapped:
        guard loaded.pack.locked else { return unchanged }
        loaded.failure = nil
        return (.restarting(loaded), [.restart(pack: loaded.pack.quiz.slug)])
      // Rejected: no questions are shown and no request is out.
      case .loaded, .closed, .loadFailed, .answered, .backTapped, .cancelTapped, .saved,
        .saveFailed, .restarted, .restartFailed:
        return unchanged
      }

    case .answering(let loaded, var draft):
      switch event {
      case .answered(let answer):
        let questions = loaded.pack.quiz.questions
        guard questions.indices.contains(draft.index) else { return unchanged }
        draft.answers[questions[draft.index].id] = answer
        draft.index += 1
        guard draft.index >= questions.count else { return (.answering(loaded, draft), []) }
        let request = SaveQuizAnswersRequest(
          pack: loaded.pack.quiz.slug, version: loaded.pack.quiz.version, answers: draft.answers)
        return (.saving(loaded, draft), [.save(request)])
      case .backTapped:
        guard draft.index > 0 else { return (.loaded(loaded), []) }
        draft.index -= 1
        return (.answering(loaded, draft), [])
      case .cancelTapped: return (.loaded(loaded), [])
      // Rejected: the questions stay as they are until answered or left.
      case .appeared, .loaded, .closed, .loadFailed, .startTapped, .saved, .saveFailed,
        .answerAgainTapped, .restarted, .restartFailed:
        return unchanged
      }

    case .saving(var loaded, let draft):
      switch event {
      case .saved(let pack):
        loaded.pack = pack
        loaded.failure = nil
        return (.loaded(loaded), [])
      case .saveFailed(.unavailable):
        // Back to the last question with every answer kept, so sending again is one tap.
        loaded.failure = .unavailable
        return (.answering(loaded, QuizDraft(index: draft.index - 1, answers: draft.answers)), [])
      case .saveFailed(let failure):
        loaded.failure = failure
        return (.loading(loaded), [.load])
      // Rejected: one save at a time.
      case .appeared, .loaded, .closed, .loadFailed, .startTapped, .answered, .backTapped,
        .cancelTapped, .answerAgainTapped, .restarted, .restartFailed:
        return unchanged
      }

    case .restarting(var loaded):
      switch event {
      case .restarted(let pack):
        loaded.pack = pack
        return (.loaded(loaded), [])
      case .restartFailed(let failure):
        loaded.failure = failure
        return (.loaded(loaded), [])
      // Rejected: one request at a time.
      case .appeared, .loaded, .closed, .loadFailed, .startTapped, .answered, .backTapped,
        .cancelTapped, .saved, .saveFailed, .answerAgainTapped:
        return unchanged
      }
    }
  }
}
