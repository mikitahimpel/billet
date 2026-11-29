import { Schema } from "effect";
import { Color, Point, Stroke } from "@billet/contracts-domain/ink";
import { PairGameKind, PairGameRoundId } from "@billet/contracts-domain/pair-game";

export const PresenceState = Schema.Literals(["idle", "drawing"]);
export type PresenceState = typeof PresenceState.Type;

/** Picked by the sender; unique only among that sender's open strokes. */
export const LiveStrokeId = Schema.Int.check(
  Schema.isBetween({ minimum: 0, maximum: 2_147_483_647 }),
);
export type LiveStrokeId = typeof LiveStrokeId.Type;

/** Per `StrokePoints` frame; a sender batches every 30 to 50 ms. */
export const maxLivePoints = 64;

export const LivePoints = Schema.Array(Point).check(
  Schema.isNonEmpty(),
  Schema.isMaxLength(maxLivePoints),
);

/** Points per `StrokesShown` frame, across its strokes; a longer stroke is thinned to fit. */
export const maxShownPoints = 800;
/** Strokes per `StrokesShown` frame. */
export const maxShownStrokes = 64;
/** Ids per `StrokesKept` frame, the live drawing's stroke limit. */
export const maxKeptStrokes = 500;

/** A finished stroke under the live id its sender gave it. */
export const ShownStroke = Schema.Struct({
  id: LiveStrokeId,
  color: Color,
  width: Schema.Finite,
  points: Schema.Array(Point).check(Schema.isNonEmpty(), Schema.isMaxLength(maxShownPoints)),
});
export type ShownStroke = typeof ShownStroke.Type;

export const ShownStrokes = Schema.Array(ShownStroke).check(
  Schema.isNonEmpty(),
  Schema.isMaxLength(maxShownStrokes),
);

/** Where a finger is in a pair game: a cell or a piece, as the game counts them; -1 has left. */
export const GameCursorAt = Schema.Int.check(Schema.isBetween({ minimum: -1, maximum: 999 }));

export const KeptStrokeIds = Schema.Array(LiveStrokeId).check(Schema.isMaxLength(maxKeptStrokes));

export const ClientMessage = Schema.TaggedUnion({
  /** A socket that leaves `lastCatSeq` out is sent no cat frames. Each flag below subscribes to
   * its server message. */
  Resume: {
    lastSeq: Schema.Int,
    lastCatSeq: Schema.optionalKey(Schema.Int),
    activity: Schema.optionalKey(Schema.Boolean),
    /** Asks for every reaction change after this `rev`. Left out, none. */
    lastReactionRev: Schema.optionalKey(Schema.Int),
    shop: Schema.optionalKey(Schema.Boolean),
    lists: Schema.optionalKey(Schema.Boolean),
    moods: Schema.optionalKey(Schema.Boolean),
    guess: Schema.optionalKey(Schema.Boolean),
    riddle: Schema.optionalKey(Schema.Boolean),
    /** Asks for `GameMoved` and the partner's `GameCursor`. Nothing is replayed on resume. */
    games: Schema.optionalKey(Schema.Boolean),
    /** Asks for `StreakChanged` with the pair's love streak now, and after each change to it. */
    streak: Schema.optionalKey(Schema.Boolean),
  },
  /** From a client that does not stream. */
  Stroke: { stroke: Stroke },
  Presence: { state: PresenceState },
  /** Its points follow in `StrokePoints`. */
  StrokeBegin: { id: LiveStrokeId, color: Color, width: Schema.Finite },
  /** Canvas coordinates. */
  StrokePoints: { id: LiveStrokeId, points: LivePoints },
  StrokeEnd: { id: LiveStrokeId },
  /** For both partners. */
  Clear: {},
  /** Finished strokes sent again whole: each replaces the partner's copy with its id. */
  StrokesShown: { strokes: ShownStrokes },
  /** Every finished stroke on the sender's canvas now: the partner drops the sender's others. */
  StrokesKept: { ids: KeptStrokeIds },
  /** Relayed to the partner's sockets that follow games, never stored. */
  GameCursor: { game: PairGameKind, round: PairGameRoundId, at: GameCursorAt },
});
export type ClientMessage = typeof ClientMessage.Type;
