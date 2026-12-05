import { Context, Effect, Layer, Ref } from "effect";
import type { TierGameId } from "@billet/contracts-tiers/tiers-api";

/** Makes a new game's or own theme's id. The live one is random; tests count. */
export class TierGameIds extends Context.Service<
  TierGameIds,
  { readonly next: Effect.Effect<TierGameId> }
>()("@billet/backend-tiers/TierGameIds") {
  /** A random UUID: unguessable, so a game id alone never opens another pair's game. */
  static readonly random = Layer.succeed(TierGameIds, {
    next: Effect.sync(() => crypto.randomUUID()),
  });

  /** `game-1`, `game-2`, … */
  static readonly counting = Layer.effect(
    TierGameIds,
    Effect.map(Ref.make(0), (count) => ({
      next: Ref.updateAndGet(count, (n) => n + 1).pipe(Effect.map((n) => `game-${n}`)),
    })),
  );
}
