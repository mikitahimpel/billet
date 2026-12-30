import { Effect } from "effect";
import { Digest } from "effect/crypto";
import type { PairId } from "@billet/contracts-domain/pair-id";

const encoder = new TextEncoder();

/**
 * A pair's `pair_ref` in Basin: the first 16 hex digits of SHA-256 over a fixed prefix and the id.
 * One-way; the admin computes it from the pair ids it knows.
 */
export const pairHashOf = (pairId: PairId): Effect.Effect<string, never, Digest.Digest> =>
  Effect.gen(function* () {
    const digest = yield* Digest.Digest;
    const hex = yield* digest
      .digestHex(Digest.sha256, encoder.encode(`billet-pair:${pairId}`))
      .pipe(Effect.orDie);
    return hex.slice(0, 16);
  });

/**
 * The row id of a server event with a `onceKey`: SHA-256 over a fixed prefix and the key, in a
 * UUID's shape, so every record of the same key carries one id and queries count it once.
 */
export const onceIdOf = (key: string): Effect.Effect<string, never, Digest.Digest> =>
  Effect.gen(function* () {
    const digest = yield* Digest.Digest;
    const hex = yield* digest
      .digestHex(Digest.sha256, encoder.encode(`billet-event:${key}`))
      .pipe(Effect.orDie);
    return [
      hex.slice(0, 8),
      hex.slice(8, 12),
      hex.slice(12, 16),
      hex.slice(16, 20),
      hex.slice(20, 32),
    ].join("-");
  });
