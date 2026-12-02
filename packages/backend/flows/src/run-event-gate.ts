import { Context, type Effect } from "effect";

/**
 * Drops a run's repeated events (a reload, a retried request) so each step counts once per run.
 * Keys are hashes and live only about as long as a run, never in D1 (docs/web-flows.md#step-counts).
 * Best effort: a key it has lost lets one duplicate through, which the counts tolerate.
 */
export class RunEventGate extends Context.Service<
  RunEventGate,
  {
    /** True the first time a key is seen; it is remembered from then on. */
    readonly first: (key: string) => Effect.Effect<boolean>;
  }
>()("@billet/backend-flows/RunEventGate") {}
