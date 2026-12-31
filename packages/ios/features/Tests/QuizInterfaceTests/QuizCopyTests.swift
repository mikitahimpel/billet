import QuizInterface
import Testing

struct QuizCopyTests {
  @Test func theHowManyLineIsLeftOutWhereTheQuestionSaysIt() {
    #expect(QuizCopy.pickHint(question: "Pick up to two for a long weekend away.", max: 2) == nil)
    #expect(QuizCopy.pickHint(question: "What matters most at home?", max: 2) == "Pick up to 2.")
    #expect(QuizCopy.pickHint(question: "What matters most at home?", max: 1) == "Pick one.")
  }

  @Test func theSavedPageNamesThePartnerOrSaysYourPartner() {
    #expect(QuizCopy.savedLine(paired: true, partner: "Sam").contains("When Sam answers"))
    #expect(
      QuizCopy.savedLine(paired: true, partner: QuizCopy.fallbackPartner)
        .contains("When your partner answers"))
    #expect(
      QuizCopy.partnerNotYet(QuizCopy.fallbackPartner) == "Your partner hasn't answered yet")
    #expect(QuizCopy.pictureCaption(QuizCopy.fallbackPartner) == "Your partner")
    #expect(QuizCopy.pictureCaption("mia") == "Mia")
  }
}
