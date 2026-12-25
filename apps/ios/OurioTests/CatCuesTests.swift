import Testing
@testable import Billet

struct CatCuesTests {
    @Test func aCueWaitsForItsDelayAndForHerThenIsCountedAsCome() {
        var cues = CatCues()
        cues.ask(.happy, at: 0, after: 1)
        #expect(cues.next(at: 0.5) { _ in true } == nil)
        #expect(cues.next(at: 1.5) { _ in false } == nil)
        #expect(cues.next(at: 2) { _ in true } == .happy)
        #expect(cues.next(at: 2.1) { _ in true } == nil)
    }

    @Test func aCueSheCannotDoInTimeIsDropped() {
        var cues = CatCues()
        cues.ask(.startle, at: 0)
        #expect(cues.next(at: 0.2) { _ in false } == nil)
        #expect(cues.next(at: 1) { _ in true } == nil)
        // Dropped, not come: it may be asked again at once.
        #expect(cues.allows(.startle, at: 1))
    }

    @Test func noCueComesAgainWithinItsGap() {
        var cues = CatCues()
        cues.ask(.wave, at: 0)
        #expect(cues.next(at: 0) { _ in true } == .wave)
        cues.ask(.wave, at: 60)
        #expect(cues.next(at: 60) { _ in true } == nil)
        cues.ask(.wave, at: CatCues.Cue.wave.gap + 1)
        #expect(cues.next(at: CatCues.Cue.wave.gap + 1) { _ in true } == .wave)
    }

    @Test func aCueStoodInForCountsAsCome() {
        var cues = CatCues()
        cues.ask(.startle, at: 0)
        cues.mark(.startle, at: 0)
        #expect(cues.next(at: 0) { _ in true } == nil)
        #expect(!cues.allows(.startle, at: 10))
    }
}
