import MomentsInterface
import Testing

@Suite struct MomentWallTests {
  @Test func plusHangsMoreThanTheFreeWall() {
    #expect(MomentWall.slots(hasPlus: false) == MomentWall.freeSlots)
    #expect(MomentWall.slots(hasPlus: true) == MomentWall.plusSlots)
    #expect(MomentWall.plusSlots > MomentWall.freeSlots)
  }

  @Test(arguments: [MomentWall.freeSlots, MomentWall.plusSlots])
  func aPinAddsUntilTheWallIsFullThenSwapsTheOldest(slots: Int) {
    #expect(MomentWall.pinning(pinned: 0, slots: slots) == .add)
    #expect(MomentWall.pinning(pinned: slots - 1, slots: slots) == .add)
    #expect(MomentWall.pinning(pinned: slots, slots: slots) == .swapOldest)
  }

  @Test func afterPlusEndsANewPinPastTheFreeWallIsRefused() {
    let free = MomentWall.freeSlots
    #expect(MomentWall.pinning(pinned: free + 1, slots: free) == .refuse)
    #expect(MomentWall.pinning(pinned: MomentWall.plusSlots, slots: free) == .refuse)
  }

  @Test func theWallShowsEveryPhotoPinnedWhilePlusWasOn() {
    let free = MomentWall.freeSlots
    #expect(MomentWall.shown(pinned: 0, slots: free) == free)
    #expect(MomentWall.shown(pinned: free, slots: free) == free)
    #expect(MomentWall.shown(pinned: free + 2, slots: free) == free + 2)
    #expect(MomentWall.shown(pinned: 0, slots: MomentWall.plusSlots) == MomentWall.plusSlots)
    #expect(MomentWall.shown(pinned: MomentWall.plusSlots + 3, slots: free) == MomentWall.plusSlots)
  }
}
