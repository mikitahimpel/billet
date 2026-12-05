import { Effect, Layer, Ref } from "effect";
import { describe, expect, it } from "vitest";
import { registry } from "@billet/backend-flags/experiments";
import { FeatureHooks } from "@billet/backend-modules/feature-hooks";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import * as databaseSchema from "../src/database-schema.ts";
import * as directorySchema from "../src/directory-schema.ts";
import {
  allExperiments,
  experimentsWith,
  FeatureHooksLive,
  featureModules,
  type PlatformModule,
} from "../src/feature-modules.ts";
import type { WorkerEnv } from "../src/worker-env.ts";
import { getTableName, tablesOf } from "./table-columns.ts";

const env = {} as WorkerEnv;
const pair = "pair-1" as PairId;
const ana = "ana" as UserId;
const ben = "ben" as UserId;

const fakeModule = (
  key: string,
  calls: Ref.Ref<ReadonlyArray<string>>,
  options: { readonly failing?: boolean } = {},
): PlatformModule => ({
  key,
  flags: [
    {
      key,
      kind: "flag",
      variants: { off: 1, on: 0 },
      default: "off",
      exposure: 100,
      status: "draft",
      killed: false,
    },
  ],
  tables: [],
  routes: () => Layer.empty,
  hooks: () => ({
    pairEnded: (pairId, members) =>
      options.failing === true
        ? Effect.die("broken")
        : Ref.update(calls, (all) => [...all, `${key} ended ${pairId} ${members.join(",")}`]),
    accountDeleted: (userId, pairs) =>
      Ref.update(calls, (all) => [...all, `${key} deleted ${userId} ${pairs.join(",")}`]),
  }),
});

describe("the module registry", () => {
  // The deploy drops a table its schema entry doesn't see, so every module table must be in it.
  it("lists the same module tables as the schema the deploy reads", () => {
    const directory = new Set(tablesOf(directorySchema).map(getTableName));
    const inEntry = tablesOf(databaseSchema)
      .map(getTableName)
      .filter((name) => !directory.has(name));
    const declared = featureModules.flatMap(({ tables }) => tables.map(({ name }) => name));
    expect(declared.length).toBeGreaterThan(0);
    expect(inEntry.toSorted()).toEqual(declared.toSorted());
  });

  it("serves the core registry and every registered module's flags", () => {
    const moduleKeys = featureModules.flatMap((module) => module.flags.map(({ key }) => key));
    expect(allExperiments.map(({ key }) => key)).toEqual([
      ...registry.map(({ key }) => key),
      ...moduleKeys,
    ]);
  });

  it("adds a module's flag, and nothing of it once the module is left out", async () => {
    const calls = await Effect.runPromise(Ref.make<ReadonlyArray<string>>([]));
    const added = experimentsWith(registry, [fakeModule("fake-game", calls)]);
    expect(added.map(({ key }) => key)).toContain("fake-game");
    expect(experimentsWith(registry, []).map(({ key }) => key)).not.toContain("fake-game");
  });

  it("refuses a flag key that is already taken", async () => {
    const calls = await Effect.runPromise(Ref.make<ReadonlyArray<string>>([]));
    const taken = registry[0]?.key ?? "plus";
    expect(() => experimentsWith(registry, [fakeModule(taken, calls)])).toThrow(/twice/);
  });

  it("runs every module's hooks, and the others still run when one fails", async () => {
    const calls = await Effect.runPromise(
      Effect.gen(function* () {
        const calls = yield* Ref.make<ReadonlyArray<string>>([]);
        const modules = [
          fakeModule("first", calls),
          fakeModule("broken", calls, { failing: true }),
          fakeModule("last", calls),
        ];
        yield* FeatureHooks.use((hooks) =>
          Effect.andThen(hooks.pairEnded(pair, [ana, ben]), hooks.accountDeleted(ana, [pair])),
        ).pipe(Effect.provide(FeatureHooksLive(env, modules)));
        return yield* Ref.get(calls);
      }),
    );
    expect(calls).toEqual([
      "first ended pair-1 ana,ben",
      "last ended pair-1 ana,ben",
      "first deleted ana pair-1",
      "broken deleted ana pair-1",
      "last deleted ana pair-1",
    ]);
  });
});
