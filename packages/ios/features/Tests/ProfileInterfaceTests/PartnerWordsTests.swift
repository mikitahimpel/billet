import Foundation
import ProfileInterface
import Testing

/// Copy names the other partner by name, or "your partner" while this phone lacks it, never by the
/// avatar's "Partner" label.
@Suite struct PartnerWordsTests {
  private func couple(names: [String: String]?) -> Couple {
    Couple(partners: ["L", "M"], togetherSince: .now, viewer: "L", names: names)
  }

  @Test func anUnnamedPartnerIsYourPartner() {
    let words = couple(names: ["L": "Mikita"]).words(for: "M")
    #expect(words.subject == "your partner")
    #expect(words.sentenceStart == "Your partner")
    #expect(words.possessive == "your partner's")
    #expect(words.sentenceStartPossessive == "Your partner's")
  }

  @Test func aNamedPartnerIsTheirName() {
    let words = couple(names: ["M": "Ilya"]).words(for: "M")
    #expect(words.subject == "Ilya")
    #expect(words.sentenceStart == "Ilya")
    #expect(words.possessive == "Ilya's")
    #expect(words.sentenceStartPossessive == "Ilya's")
  }

  @Test func aPlaceholderIsCapitalisedOnlyAtASentenceStart() {
    let words = PartnerWords(name: nil)
    let text = "{partner} saw it. Ask {partner} about it! \"{partner} knows.\""
    #expect(
      words.filling("{partner}", in: text)
        == "Your partner saw it. Ask your partner about it! \"Your partner knows.\"")
    #expect(
      PartnerWords(name: "Ilya").filling("{partner}", in: text).hasPrefix("Ilya saw it. Ask Ilya"))
  }

  @Test func anEmptyNameCountsAsNone() {
    let couple = couple(names: ["M": ""])
    #expect(couple.knownName(of: "M") == nil)
    #expect(couple.words(for: "M").subject == "your partner")
    #expect(couple.name(of: "M") == "Partner")
  }
}
