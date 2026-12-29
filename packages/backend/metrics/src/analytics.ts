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
