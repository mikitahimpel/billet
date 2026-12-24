// Composition root of the `Api` Worker: wires platform pieces together and holds no logic.
import { runAnalyticsBackfill } from "@billet/backend-platform/analytics-backfill";
import { DemoRoom } from "@billet/backend-platform/demo-room-durable-object";
import { routeDemo } from "@billet/backend-platform/demo-route";
import { respondApi } from "@billet/backend-platform/api-fetch";
import { PairRoom } from "@billet/backend-platform/pair-room-durable-object";
import type { WorkerEnv } from "@billet/backend-platform/worker-env";

export { DemoRoom, PairRoom };

export default {
  fetch: (request, env, ctx) => routeDemo(request, env.DEMO_ROOM) ?? respondApi(request, env, ctx),
  // The cron in alchemy.run.ts: the one-off copy of D1's event counters into Basin.
  scheduled: (controller, env, ctx) =>
    ctx.waitUntil(runAnalyticsBackfill(env.DB, env.EVENT_STREAM, controller.scheduledTime)),
} satisfies ExportedHandler<WorkerEnv>;
