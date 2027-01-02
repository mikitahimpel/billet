import Foundation
import ProfileInterface
import Testing

@Suite struct CoupleStoreTests {
  final class File {
    var couple: Couple?
    var saves = 0
  }

  func store(_ file: File) -> CoupleStore {
    CoupleStore(
      load: { file.couple },
      save: {
        file.couple = $0
        file.saves += 1
      },
      photoURL: { URL(filePath: "/dev/null/\($0)") })
  }

  @Test func withNothingSavedTheStarterIsSavedAtOnce() {
    let file = File()
    let couple = store(file).couple
    #expect(file.couple == couple)
    #expect(couple.partners == ["L", "M"])
  }

  @Test func adoptingKeepsTheHoldersMonogramAndSavesOnce() {
    let file = File()
    let couple = store(file)
    couple.setViewer("M")
    couple.adopt(pairID: "p", me: "u2", partner: "u1")
    couple.adopt(pairID: "p", me: "u2", partner: "u1")
    #expect(couple.couple.viewer == "M")
    #expect(couple.couple.pair == PairMembers(pairID: "p", users: ["M": "u2", "L": "u1"]))
    #expect(file.saves == 3)
  }

  @Test func thePartnerIsCalledByTheirNameAndPartnerUntilItArrivesNeverByTheirLetter() {
    let file = File()
    let couple = store(file)
    #expect(couple.name(of: "M") == "Partner")
    #expect(couple.sentenceStart("M") == "Your partner")
    #expect(couple.subject("M") == "your partner")
    #expect(couple.sentenceStart("L") == "You")
    #expect(couple.subject("L") == "you")
    couple.update(names: ["L": "Ben", "M": "Anna"], togetherSince: couple.couple.togetherSince)
    #expect(couple.name(of: "M") == "Anna")
    #expect(couple.sentenceStart("M") == "Anna")
    #expect(couple.sentenceStart("L") == "Ben")
    #expect(couple.subject("L") == "Ben")
  }

  @Test func theViewerIsFixedOncePaired() {
    let file = File()
    let couple = store(file)
    couple.adopt(pairID: "p", me: "u1", partner: "u2")
    couple.setViewer("M")
    #expect(couple.couple.viewer == "L")
    couple.leavePair()
    couple.setViewer("M")
    #expect(couple.couple.viewer == "M")
  }

  @Test func leavingThePairForgetsThePartnersNameAndKeepsTheHolders() {
    let file = File()
    let couple = store(file)
    couple.adopt(pairID: "p", me: "u1", partner: "u2")
    _ = couple.take(PairProfile(myName: "Lu", partnerName: "Mia"))
    #expect(couple.name(of: "M") == "Mia")
    couple.leavePair()
    #expect(couple.name(of: "M") == "Partner")
    #expect(file.couple?.names?["L"] == "Lu")
  }

  @Test func onlyAChangedDayCountsAsChosen() {
    let file = File()
    let couple = store(file)
    couple.update(names: ["L": "Lu"], togetherSince: couple.couple.togetherSince)
    #expect(couple.couple.togetherSinceChosen == nil)
    couple.update(names: ["L": "Lu"], togetherSince: .distantPast)
    #expect(couple.couple.togetherSinceChosen == true)
  }

  @Test func namesAreTrimmed() {
    let file = File()
    let couple = store(file)
    couple.update(names: ["L": "  Lu "], togetherSince: .distantPast)
    #expect(couple.name(of: "L") == "Lu")
    #expect(couple.initial(of: "L") == "L")
    #expect(file.couple?.togetherSince == .distantPast)
  }

  @Test func theUnnamedPartnerHasNoInitialPairedOrNot() {
    let file = File()
    let couple = store(file)
    couple.update(names: ["L": "Sam"], togetherSince: .distantPast)
    #expect(couple.initial(of: "M") == nil)
    #expect(couple.name(of: "M") == "Partner")
    couple.adopt(pairID: "p", me: "u1", partner: "u2")
    #expect(couple.initial(of: "L") == "S")
    #expect(couple.initial(of: "M") == nil)
    #expect(couple.name(of: "M") == "Partner")
    couple.update(names: ["L": "Sam", "M": "Mia"], togetherSince: .distantPast)
    #expect(couple.initial(of: "M") == "M")
    #expect(couple.name(of: "M") == "Mia")
    couple.update(names: [:], togetherSince: .distantPast)
    #expect(couple.initial(of: "L") == nil)
    // After an unpair and a pair with someone new, the old partner's monogram is still nobody's name.
    couple.leavePair()
    #expect(couple.name(of: "M") == "Partner")
    couple.adopt(pairID: "p2", me: "u1", partner: "u3")
    #expect(couple.initial(of: "M") == nil)
    #expect(couple.name(of: "M") == "Partner")
  }

  @Test func theHolderWhoSkippedTheirNameIsYouNeverTheirMonogram() {
    let file = File()
    let couple = store(file)
    couple.update(names: ["L": "  "], togetherSince: .distantPast)
    #expect(couple.name(of: "L") == "You")
    #expect(couple.initial(of: "L") == nil)
    #expect(couple.couple.greeting == "How are you?")
    #expect(couple.couple.subject("L") == "you")
    #expect(couple.couple.subject("M") == "your partner")
    couple.update(names: ["L": "Sam", "M": "Mia"], togetherSince: .distantPast)
    #expect(couple.name(of: "L") == "Sam")
    #expect(couple.couple.greeting == "How are you, Sam?")
    #expect(couple.couple.subject("L") == "Sam")
    #expect(couple.couple.subject("M") == "Mia")
  }

  @Test func onASharedPhoneTheOtherMonogramIsPartnerNotYou() {
    let file = File()
    let couple = store(file)
    couple.setViewer("M")
    #expect(couple.name(of: "M") == "You")
    #expect(couple.name(of: "L") == "Partner")
    #expect(couple.initial(of: "L") == nil)
  }
}
