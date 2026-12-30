import Foundation
import Pet

/// A server-run test and the variants this build has. An unlisted variant is ignored, so the
/// server never turns on what App Review hasn't seen. Add one only with complete screens for every
/// variant; `docs/experiments.md` has the steps.
public struct Experiment: Hashable, Sendable {
  public let key: String
  public let variants: Set<String>

  public init(key: String, variants: Set<String>) {
    self.key = key
    self.variants = variants
  }

  /// A Labs setting the server can set too: one variant per case, named as `remoteVariant` says.
  public init<Choice: RemoteChoice>(key: String, choices: Choice.Type) {
    self.init(key: key, variants: Set(Choice.allCases.map(\.remoteVariant)))
  }
}

/// A Labs setting whose cases are the variants of a remote flag. A variant id is the case's raw
/// value in kebab-case (`amberLantern` is `amber-lantern`), as the server's registry names it.
public protocol RemoteChoice: CaseIterable, RawRepresentable<String> {}

extension RemoteChoice {
  /// The id the server uses for this case.
  public var remoteVariant: String {
    rawValue.reduce(into: "") { id, character in
      if character.isUppercase { id += "-" }
      id += character.lowercased()
    }
  }

  /// The case a variant id names, or `nil` for a variant this build does not have.
  public init?(remoteVariant variant: String) {
    guard let match = Self.allCases.first(where: { $0.remoteVariant == variant }) else {
      return nil
    }
    self = match
  }
}

extension RoomLighting: RemoteChoice {}
extension WindowView: RemoteChoice {}
extension HomeVariant: RemoteChoice {}

public enum Experiments {
  /// How the rooms are lit (Labs > Lighting).
  public static let roomLighting = Experiment(key: "room-lighting", choices: RoomLighting.self)

  /// What the room's window looks out on (Labs > View). Only the view: no weather or hour.
  public static let windowView = Experiment(key: "window-view", choices: WindowView.self)

  /// How Home is laid out around the room (Labs > Home).
  public static let homeLayout = Experiment(key: "home-layout", choices: HomeVariant.self)

  /// Which of Ourio's rooms a new pair gets: both, only the Room, or only the City.
  public static let rooms = Experiment(key: "rooms", choices: RoomsVariant.self)

  /// How the rooms' static shell is made: built live or loaded baked (Labs > Room shell).
  /// Setting everyone to `live`, the default, is the way back.
  public static let roomShell = Experiment(key: "room-shell", choices: RoomShell.self)

  /// Whether the pair sees the hints after the onboarding: `hold` is the holdout, 10% of pairs.
  public static let hints = Experiment(key: "hints", variants: ["show", "hold"])

  /// Whether the pair gets the mysteries told in the room (`StoryVariant`).
  public static let story = Experiment(key: "story", choices: StoryVariant.self)

  /// Whether the pair gets Sudoku for two and A way up (`PuzzlesVariant`).
  public static let puzzles = Experiment(key: "pair-puzzles", choices: PuzzlesVariant.self)

  /// Whether the pair gets Two keys (`docs/games-next.md`). Off, nothing of it shows.
  public static let twoKeys = Experiment(key: "two-keys", variants: ["off", "on"])

  /// Whether the pair gets Checkers (`docs/checkers.md`). Off, nothing of it shows.
  public static let checkers = Experiment(key: "checkers", variants: ["off", "on"])

  /// Whether the pair gets the kitchen (`docs/kitchen-cooking.md`). Off, nothing of it shows.
  public static let kitchen = Experiment(key: "kitchen", variants: ["off", "on"])

  /// Whether the pair can hide the toy mouse for each other (`docs/mischief.md`). Off, nothing of it shows.
  public static let mischief = Experiment(key: "mischief", variants: ["off", "on"])

  /// Whether the pair can teach the cat tricks (`docs/cat-school.md`). Off, nothing of it shows.
  public static let catSchool = Experiment(key: "cat-school", variants: ["off", "on"])

  /// Whether the pair has the chest "Play together" in Release, its games part of Ourio Plus with
  /// the first of each free (`docs/games-in-room.md`). Off, there is no chest outside Labs.
  public static let playPlace = Experiment(key: "play-place", variants: ["off", "on"])

  public static let all: [Experiment] = [
    roomLighting, windowView, homeLayout, rooms, roomShell, hints, story, puzzles, mischief,
    catSchool, twoKeys, checkers, kitchen, playPlace,
  ]
}

/// The variants the server last gave this pair, kept for the next launch and offline. Each answer
/// replaces the whole set, so an experiment the server stops listing disappears here too.
public struct RemoteFlags: Codable, Equatable, Sendable {
  /// The most experiments kept. The server runs a handful; this stops a bad answer filling storage.
  public static let limit = 50

  private(set) var assigned: [String: String]

  public init(assignments: [String: String] = [:]) {
    assigned = Dictionary(
      uniqueKeysWithValues: assignments.sorted { $0.key < $1.key }.prefix(Self.limit).map { $0 })
  }

  public var isEmpty: Bool { assigned.isEmpty }

  /// These flags with `experiment` forced to `variant` on this phone, whatever the server gave.
  public func setting(_ experiment: Experiment, to variant: String) -> RemoteFlags {
    var assignments = assigned
    assignments[experiment.key] = variant
    return RemoteFlags(assignments: assignments)
  }

  /// The variant for `experiment` if the server gave one and this build has it.
  public func variant(of experiment: Experiment) -> String? {
    assigned[experiment.key].flatMap { experiment.variants.contains($0) ? $0 : nil }
  }

  /// The case the server gave for `experiment`, if it gave one and this build has it.
  public func choice<Choice: RemoteChoice>(
    of experiment: Experiment, as _: Choice.Type = Choice.self
  ) -> Choice? {
    variant(of: experiment).flatMap(Choice.init(remoteVariant:))
  }

  public init(from decoder: any Decoder) throws {
    let all = try decoder.singleValueContainer().decode([String: String].self)
    self.init(assignments: all)
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(assigned)
  }
}
