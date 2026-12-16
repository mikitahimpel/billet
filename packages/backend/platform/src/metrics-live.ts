import { Layer } from "effect";
import { Metrics } from "@billet/backend-metrics/metrics";
import { EventStoreLive } from "./event-store-live.ts";
import { MetricsRepositoryLive } from "./metrics-repository-live.ts";
import type { WorkerEnv } from "./worker-env.ts";

/** D1's counters and Basin's stream together. Build it once per request, as D1 asks. */
export const MetricsLive = (env: WorkerEnv): Layer.Layer<Metrics> =>
  Metrics.layer.pipe(
    Layer.provide(MetricsRepositoryLive(env.DB)),
    Layer.provide(EventStoreLive(env.EVENT_STREAM, env.DB)),
  );
