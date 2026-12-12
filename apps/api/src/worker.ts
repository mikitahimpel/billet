// Composition root of the `Api` Worker: wires platform pieces together and holds no logic.
import { roomWithCrashReports, withCrashReports } from "@billet/backend-platform/crash-reports";
import { DemoRoom as DemoRoomBase } from "@billet/backend-platform/demo-room-durable-object";
import { routeDemo } from "@billet/backend-platform/demo-route";
import { respondApi } from "@billet/backend-platform/api-fetch";
import { PairRoom as PairRoomBase } from "@billet/backend-platform/pair-room-durable-object";
import type { WorkerEnv } from "@billet/backend-platform/worker-env";

export const PairRoom = roomWithCrashReports(PairRoomBase);
export const DemoRoom = roomWithCrashReports(DemoRoomBase);

export default withCrashReports<WorkerEnv>({
  fetch: (request, env, ctx) => routeDemo(request, env.DEMO_ROOM) ?? respondApi(request, env, ctx),
});
