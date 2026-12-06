import Foundation
import Testing

@testable import BilletKit

struct CardFaceTests {
  let words = CardWords(status: "Waiting for Sam's answers.", step: "See my answers")
  let older = CardWords(status: "Ten questions each.", step: "Start")

  @Test func liveWordsWinOverWhatWasRemembered() {
    let face = CardFace.decide(live: words, closed: false, failed: false, recall: .shown(older))
    #expect(face == .live(words))
  }

  @Test func beforeTheServerAnswersTheLastWordsShow() {
    let face = CardFace.decide(live: nil, closed: false, failed: false, recall: .shown(older))
    #expect(face == .remembered(older))
  }

  @Test func aPhoneThatNeverAskedDrawsThePlaceholder() {
    let face = CardFace.decide(live: nil, closed: false, failed: false, recall: nil)
    #expect(face == .placeholder)
  }

  @Test func aCardClosedLastLaunchStaysHiddenFromTheFirstFrame() {
    let face = CardFace.decide(live: nil, closed: false, failed: false, recall: .hidden)
    #expect(face == .hidden)
  }

  @Test func closedNowHidesEvenARememberedCard() {
    let face = CardFace.decide(live: nil, closed: true, failed: false, recall: .shown(older))
    #expect(face == .hidden)
  }

  @Test func aFailedLoadOffersToTryAgainInTheCardsPlace() {
    #expect(CardFace.decide(live: nil, closed: false, failed: true, recall: nil) == .failed)
    #expect(
      CardFace.decide(live: nil, closed: false, failed: true, recall: .shown(older)) == .failed)
  }

  @Test func aCardClosedLastLaunchStaysHiddenWhenTheLoadFails() {
    #expect(CardFace.decide(live: nil, closed: false, failed: true, recall: .hidden) == .hidden)
  }

  @Test func onlyAnAnswerFromTheServerIsKept() {
    #expect(CardFace.live(words).recall == .shown(words))
    #expect(CardFace.hidden.recall == .hidden)
    #expect(CardFace.remembered(words).recall == nil)
    #expect(CardFace.placeholder.recall == nil)
    #expect(CardFace.failed.recall == nil)
  }
}

struct CardMemoryTests {
  @Test func storedMemoryOutlivesTheModelThatWroteIt() throws {
    let suite = "CardMemoryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let words = CardWords(status: "Sam answered. Your turn.", step: "Answer", yourTurn: true)

    CardMemory.stored(in: defaults, key: "usCard.quiz").save(.shown(words))

    #expect(CardMemory.stored(in: defaults, key: "usCard.quiz").load() == .shown(words))
    #expect(CardMemory.stored(in: defaults, key: "usCard.tier-lists").load() == nil)
  }
}
