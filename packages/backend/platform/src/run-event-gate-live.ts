import { Effect, Layer } from "effect";
import { RunEventGate } from "@billet/backend-flows/run-event-gate";

/** Never fetched: the Cache API needs a URL, and `.invalid` can never resolve. */
const keyUrl = (key: string) => `https://flow-events.billet.invalid/${key}`;

/** About as long as a run lives without a call (docs/web-flows.md#step-counts). */
const rememberSeconds = 3600;

/**
 * Seen keys in the colo's cache, never in D1. A run that moves to another colo, or a key the cache
 * dropped, lets one duplicate through; a cache that fails lets the event through rather than lose it.
 */
export const RunEventGateLive = (cache: Cache): Layer.Layer<RunEventGate> =>
  Layer.succeed(
    RunEventGate,
    RunEventGate.of({
      first: (key) =>
        Effect.tryPromise(async () => {
          const url = keyUrl(key);
          if ((await cache.match(url)) !== undefined) return false;
          await cache.put(
            url,
            new Response("1", { headers: { "cache-control": `max-age=${rememberSeconds}` } }),
          );
          return true;
        }).pipe(Effect.orElseSucceed(() => true)),
    }),
  );
