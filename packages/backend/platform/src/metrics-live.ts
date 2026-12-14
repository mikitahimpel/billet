import { Layer } from "effect";
import { Metrics } from "@billet/backend-metrics/metrics";
import { EventStoreLive } from "./event-store-live.ts";
import { InstallRepositoryLive } from "./install-repository-live.ts";
import type { WorkerEnv } from "./worker-env.ts";

/** Basin's stream for events, D1 for installs. Build it once per request, as D1 asks. */
export const MetricsLive = (env: WorkerEnv): Layer.Layer<Metrics> =>
  Metrics.layer.pipe(
    Layer.provide(InstallRepositoryLive(env.DB)),
    Layer.provide(EventStoreLive(env.EVENT_STREAM, env.DB)),
  );
