import Wire

/// Tier lists' events, mirroring `events` in `packages/contracts/tiers/src/tiers-contract.ts`
/// (`TiersContractTests` reads it). Never a card's word, a row or a guess.
public enum TiersEvents {
  public static let opened = EventName("TiersOpened", rule: ClientEventRule(detail: .none))
  /// detail: the theme's slug.
  public static let gameStarted = EventName(
    "TiersGameStarted", rule: ClientEventRule(detail: .id, required: true))
  /// detail: the theme's slug; sent once the server kept the list.
  public static let ranked = EventName(
    "TiersRanked", rule: ClientEventRule(detail: .id, required: true))
  public static let guessed = EventName("TiersGuessed", rule: ClientEventRule(detail: .none))
  public static let sideBySideOpened = EventName(
    "TiersSideBySideOpened", rule: ClientEventRule(detail: .none))
  /// The first save of a shared list.
  public static let togetherMade = EventName(
    "TiersTogetherMade", rule: ClientEventRule(detail: .none))
  /// detail: `template` or `library`.
  public static let themeMade = EventName(
    "TiersThemeMade", rule: ClientEventRule(detail: .id, required: true))

  public static let all = [
    opened, gameStarted, ranked, guessed, sideBySideOpened, togetherMade, themeMade,
  ]
}
