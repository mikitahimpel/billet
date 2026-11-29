/// How many photos hang on the cat's wall, and what pinning one more does. A pair with Ourio Plus
/// gets the longer wall; when Plus ends every photo pinned on it stays, and only a pin past the
/// free wall is refused.
public enum MomentWall {
  public static let freeSlots = 6
  /// The room hangs these on a second, shorter garland under the first.
  public static let plusSlots = 9

  public enum Pin: Equatable, Sendable {
    case add
    /// The wall is full: the new photo goes up and the oldest pinned one comes down.
    case swapOldest
    /// More hang than the pair may pin, from a wall Plus gave them: a swap would keep it over the
    /// free size, so nothing changes.
    case refuse
  }

  public static func slots(hasPlus: Bool) -> Int {
    hasPlus ? plusSlots : freeSlots
  }

  /// What pinning one more photo does while `pinned` hang and the pair may pin up to `slots`.
  public static func pinning(pinned: Int, slots: Int) -> Pin {
    if pinned < slots { return .add }
    if pinned == slots { return .swapOldest }
    return .refuse
  }

  /// The places the wall draws: all `slots`, and any photo pinned past them while Plus was on.
  public static func shown(pinned: Int, slots: Int) -> Int {
    min(max(slots, pinned), plusSlots)
  }
}
