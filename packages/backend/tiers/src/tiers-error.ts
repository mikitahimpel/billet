import { Data } from "effect";

/** An unknown game or theme, or tier lists are closed to the caller: a route that doesn't exist. */
export class TiersNotFound extends Data.TaggedError("TiersNotFound") {}

/**
 * A list that doesn't fit the game: a card missing or unknown, a guess off the guess cards; or an
 * own theme with a repeated card or a photo that isn't the pair's.
 */
export class TiersInvalid extends Data.TaggedError("TiersInvalid") {}

/**
 * `busy`: a game is open. `open`: both lists are in, so they are locked. `unpaired`: no partner to
 * play with. `not-yours`: only the one who started a game drops it. `not-open`: the shared list
 * waits for both lists. `stale`: the shared list moved since the phone read it.
 */
export class TiersConflict extends Data.TaggedError("TiersConflict")<{
  readonly reason: "busy" | "open" | "unpaired" | "not-yours" | "not-open" | "stale";
}> {}

/** A Plus theme, a new game once the pair's free game is used, an own theme, a shared list. */
export class TiersNeedsPlus extends Data.TaggedError("TiersNeedsPlus") {}

/** Storage, pairing, flags or Plus could not answer. `reason` is a fixed label. */
export class TiersUnavailable extends Data.TaggedError("TiersUnavailable")<{
  readonly reason: string;
  readonly cause?: unknown;
}> {}
