import { Context, Effect, Layer } from "effect";
import type { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { RecapTally } from "@billet/backend-pair-room/recap";
import type { RecapUnavailable } from "./recap-error.ts";

/** The caller's pair and partner. */
export interface RecapPair {
  readonly pairId: PairId;
  readonly partnerId: UserId;
}

/** Whether the pair has Plus: `closed` where Plus is not on offer at all (as for the quiz). */
export type RecapPlus = "closed" | "offered" | "active";

/**
 * What the recap needs from outside its context. `platform` answers it: `open` from the
 * `weekly-recap` flag (always on the dev stage), `plusFor` from the Plus gate and the pair's
 * subscription, `tally` from the pair's room, `quizzesBetween` from the quiz's answers. Tests use
 * `RecapAccess.fixed`.
 */
export class RecapAccess extends Context.Service<
  RecapAccess,
  {
    readonly pairOf: (userId: UserId) => Effect.Effect<RecapPair | undefined, RecapUnavailable>;
    readonly open: (pairId: PairId, appVersion: string) => Effect.Effect<boolean, RecapUnavailable>;
    readonly plusFor: (
      userId: UserId,
      pair: RecapPair,
      appVersion: string,
    ) => Effect.Effect<RecapPlus, RecapUnavailable>;
    /** The last complete week before `at`; undefined before the room opens. */
    readonly tally: (
      pairId: PairId,
      at: EpochMillis,
    ) => Effect.Effect<RecapTally | undefined, RecapUnavailable>;
    /** Quiz packs both partners have answered in this pair, the later answer in `[from, until)`. */
    readonly quizzesBetween: (
      pair: RecapPair & { readonly userId: UserId },
      from: EpochMillis,
      until: EpochMillis,
    ) => Effect.Effect<number, RecapUnavailable>;
  }
>()("@billet/backend-recap/RecapAccess") {
  static readonly fixed = (options: {
    readonly pairs: ReadonlyMap<UserId, RecapPair>;
    readonly open: boolean;
    readonly plus: RecapPlus;
    readonly tally: RecapTally | undefined;
    readonly quizzes?: number;
  }) =>
    Layer.succeed(RecapAccess, {
      pairOf: (userId) => Effect.succeed(options.pairs.get(userId)),
      open: () => Effect.succeed(options.open),
      plusFor: () => Effect.succeed(options.plus),
      tally: () => Effect.succeed(options.tally),
      quizzesBetween: () => Effect.succeed(options.quizzes ?? 0),
    });
}
