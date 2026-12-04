import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";

/**
 * What every registered feature module does when a pair or an account goes (docs/modules.md).
 * Pairing and account deletion call it; the platform builds it from its module list, so neither
 * names a module. Failures are the module's to log: an ending pair or a deletion never waits on one.
 */
export class FeatureHooks extends Context.Service<
  FeatureHooks,
  {
    /** After the pair's room is gone. `members` are the two it had. */
    readonly pairEnded: (pairId: PairId, members: ReadonlyArray<UserId>) => Effect.Effect<void>;
    /** Before the account's rows are erased; `pairs` are every pair it was in. */
    readonly accountDeleted: (userId: UserId, pairs: ReadonlyArray<PairId>) => Effect.Effect<void>;
  }
>()("@billet/backend-modules/FeatureHooks") {
  /** No modules: for tests and for a Worker without them. */
  static readonly none = Layer.succeed(FeatureHooks, {
    pairEnded: () => Effect.void,
    accountDeleted: () => Effect.void,
  });
}
