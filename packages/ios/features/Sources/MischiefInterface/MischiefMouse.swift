/// The toy mouse as the room draws it on this phone. The seeker sees nothing of it before its tail shows or it is
/// found.
public struct MischiefMouse: Equatable, Sendable {
  public enum Pose: Equatable, Sendable {
    /// Only its tail sticks out: the hider's own mouse, or a hunt after a few misses.
    case tail
    /// Out in the open: found.
    case out
  }

  public var spot: MischiefSpot
  public var pose: Pose

  public init(spot: MischiefSpot, pose: Pose) {
    self.spot = spot
    self.pose = pose
  }
}

/// What the cat does while the pair plays. She is scenery: she watches where the seeker looks and never gives the
/// place away.
public enum MischiefCue: Equatable, Sendable {
  /// The seeker looked at a spot; she glances at it.
  case looked(at: MischiefSpot)
  /// The mouse came out there; she looks over.
  case found(at: MischiefSpot)
}
