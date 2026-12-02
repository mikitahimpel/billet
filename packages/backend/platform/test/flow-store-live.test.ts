import { env } from "cloudflare:workers";
import { Effect, Layer, Scope } from "effect";
import { beforeAll } from "vitest";
import { FlowRunStore } from "@billet/backend-flows/flow-run-store";
import { FlowStore } from "@billet/backend-flows/flow-store";
import { flowRunStoreContract } from "@billet/backend-flows/test/flow-run-store-contract";
import { flowStoreContract } from "@billet/backend-flows/test/flow-store-contract";
import { FlowRunStoreLive } from "../src/flow-run-store-live.ts";
import { FlowStoreLive } from "../src/flow-store-live.ts";
import { resetDirectory } from "./directory-migrations.ts";

const flowStoreOn = (binding: D1Database) =>
  Effect.runPromise(
    Effect.gen(function* () {
      const context = yield* Layer.buildWithScope(FlowStoreLive(binding), yield* Scope.make());
      return context.mapUnsafe.get(FlowStore.key) as FlowStore["Service"];
    }),
  );

const runStoreOn = (binding: D1Database) =>
  Effect.runPromise(
    Effect.gen(function* () {
      const context = yield* Layer.buildWithScope(FlowRunStoreLive(binding), yield* Scope.make());
      return context.mapUnsafe.get(FlowRunStore.key) as FlowRunStore["Service"];
    }),
  );

beforeAll(async () => {
  await resetDirectory();
});

// Slugs and hashes are fresh per test, so the tests share one database.
flowStoreContract("D1", () => flowStoreOn(env.DB));
flowRunStoreContract("D1", () => runStoreOn(env.DB));
