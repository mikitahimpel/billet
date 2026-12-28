/// The game modes behind an `off`/`on` flag. Labs can switch one on or off on a single phone, so a mode the server
/// keeps in `draft` can be played before any pair has an override.
public enum GameMode: String, CaseIterable, Sendable {
  case mischief
  case story
  case catSchool
  case kitchen

  public var experiment: Experiment {
    switch self {
    case .mischief: Experiments.mischief
    case .story: Experiments.story
    case .catSchool: Experiments.catSchool
    case .kitchen: Experiments.kitchen
    }
  }

  /// Whether the flags turn this mode on.
  public func isOn(in flags: RemoteFlags) -> Bool {
    flags.variant(of: experiment) == "on"
  }
}

extension RemoteFlags {
  /// These flags with each listed mode forced on or off; a mode left out keeps the server's variant.
  public func overriding(_ modes: [GameMode: Bool]) -> RemoteFlags {
    var assignments = assigned
    for (mode, on) in modes {
      assignments[mode.experiment.key] = on ? "on" : "off"
    }
    return RemoteFlags(assignments: assignments)
  }
}
