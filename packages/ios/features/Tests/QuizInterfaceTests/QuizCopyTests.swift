import QuizInterface
import Testing

struct QuizCopyTests {
  @Test func everyTopicOfTheContentHasItsOwnPicture() {
    let topics = ["little-things", "home", "plans", "weekends", "evenings", "future", "trips"]
    let pictures = topics.map(QuizCopy.emoji(topic:))
    #expect(Set(pictures).count == topics.count)
    #expect(!pictures.contains(QuizCopy.emoji(topic: "a-topic-to-come")))
  }

  @Test func theSavedPageNamesThePartnerOrSaysYourPartner() {
    #expect(QuizCopy.savedLine(paired: true, partner: "Sam").contains("When Sam answers"))
    #expect(
      QuizCopy.savedLine(paired: true, partner: QuizCopy.fallbackPartner)
        .contains("When your partner answers"))
    #expect(
      QuizCopy.partnerNotYet(QuizCopy.fallbackPartner) == "Your partner hasn't answered yet")
    #expect(QuizCopy.shortName(QuizCopy.fallbackPartner) == "Partner")
    #expect(QuizCopy.shortName("mia") == "Mia")
  }
}
