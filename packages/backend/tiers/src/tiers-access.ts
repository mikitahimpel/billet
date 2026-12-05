import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { TiersPlus } from "@billet/contracts-tiers/tiers-api";
import type { TiersUnavailable } from "./tiers-error.ts";

/** The caller's pair and partner, or none while they are not paired. */
export interface TiersPair {
  readonly pairId: PairId;
  readonly partnerId: UserId;
}

/**
 * What tier lists need from outside the module. The platform answers it: `open` from the
 * `tier-lists` flag (always on the dev stage), `plusFor` from the Plus gate and the pair's
 * subscription, `pairOf` from pairing. Tests use `TiersAccess.fixed`.
 */
export class TiersAccess extends Context.Service<
  TiersAccess,
  {
    readonly pairOf: (userId: UserId) => Effect.Effect<TiersPair | undefined, TiersUnavailable>;
    readonly open: (
      pairId: PairId | undefined,
      appVersion: string,
    ) => Effect.Effect<boolean, TiersUnavailable>;
    readonly plusFor: (
      userId: UserId,
      pair: TiersPair | undefined,
      appVersion: string,
    ) => Effect.Effect<TiersPlus, TiersUnavailable>;
    /** Whether `key` is a photo the pair uploaded and still has. */
    readonly ownsMedia: (pairId: PairId, key: string) => Effect.Effect<boolean, TiersUnavailable>;
  }
>()("@billet/backend-tiers/TiersAccess") {
  static readonly fixed = (options: {
    readonly pairs: ReadonlyMap<UserId, TiersPair>;
    readonly open: boolean;
    readonly plus: TiersPlus;
    /** The media keys every pair owns. */
    readonly media?: ReadonlyArray<string>;
  }) =>
    Layer.succeed(TiersAccess, {
      pairOf: (userId) => Effect.succeed(options.pairs.get(userId)),
      open: () => Effect.succeed(options.open),
      plusFor: (_userId, pair) => Effect.succeed(pair === undefined ? "closed" : options.plus),
      ownsMedia: (_pairId, key) => Effect.succeed(options.media?.includes(key) ?? false),
    });
}
