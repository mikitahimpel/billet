/// A game in the chest that is part of Ourio Plus (docs/games-in-room.md#ourio-plus).
/// `PlayResponse` leaves out a game this build does not know.
public enum PlayGame: String, Codable, Hashable, Sendable, CaseIterable {
  case sudoku, shelf, keys, checkers, mischief, story
}

/// `free`: Plus can't be bought here, so nothing is locked and no Plus word shows. `freeGameLeft`:
/// the pair's free game of this one is not used. `plus`: the pair has Plus. `locked`: a new game
/// needs Plus. A game going on always goes on, whatever its access.
public enum PlayAccess: String, Codable, Hashable, Sendable {
  case free
  case freeGameLeft
  case plus
  case locked
}

/// As the quiz's: the pair has Plus, may buy it, or can't see it at all.
public enum PlayPlus: String, Codable, Hashable, Sendable {
  case active
  case offered
  case closed
}

public struct PlayGameAccess: Codable, Hashable, Sendable {
  public let game: PlayGame
  public let access: PlayAccess

  public init(game: PlayGame, access: PlayAccess) {
    self.game = game
    self.access = access
  }
}

/// `GET /v1/play`: every Plus game of the chest with its access for the pair.
public struct PlayResponse: Codable, Hashable, Sendable {
  public let plus: PlayPlus
  public let games: [PlayGameAccess]

  public init(plus: PlayPlus, games: [PlayGameAccess]) {
    self.plus = plus
    self.games = games
  }

  private enum CodingKeys: String, CodingKey {
    case plus, games
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plus = try container.decode(PlayPlus.self, forKey: .plus)
    games = try container.decodeLossyArray(PlayGameAccess.self, forKey: .games)
  }

  /// The access of `game`; a game the server did not list is open, as with the place off.
  public func access(of game: PlayGame) -> PlayAccess {
    games.first { $0.game == game }?.access ?? .free
  }
}
