/// Whether a pair has the two puzzles on the Us tab's Games shelf: the `pair-puzzles` experiment.
/// Off for everyone the server says nothing to, and for any variant this build lacks.
public enum PuzzlesVariant: String, CaseIterable, Sendable, RemoteChoice {
  case off
  case on

  public static func resolved(remote: RemoteFlags) -> PuzzlesVariant {
    remote.choice(of: Experiments.puzzles) ?? .off
  }

  public var isOn: Bool { self == .on }
}
