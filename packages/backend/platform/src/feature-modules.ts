import type { SQLiteTable } from "drizzle-orm/sqlite-core";
import { Effect, Layer, type Schema } from "effect";
import type { HttpRouter } from "effect/http";
import type { AuthService } from "@billet/backend-auth/auth-service";
import {
  defineExperiments,
  type Experiment,
  type ExperimentSpec,
  registry,
} from "@billet/backend-flags/experiments";
import type { FlagsService } from "@billet/backend-flags/flags-service";
import type { Metrics } from "@billet/backend-metrics/metrics";
import { FeatureHooks } from "@billet/backend-modules/feature-hooks";
import type { PartnerPush } from "@billet/backend-modules/partner-push";
import type { MediaStore } from "@billet/backend-notes/media-store";
import type { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import type { PaymentsConfig } from "@billet/backend-payments/payments-config";
import type { PlusGate } from "@billet/backend-payments/plus-gate";
import type { PlusService } from "@billet/backend-payments/plus-service";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { tiersModule } from "./modules/tiers.ts";
import type { WorkerEnv } from "./worker-env.ts";

/**
 * The platform's services a module's routes may use. Anything else a module needs it builds
 * itself, from `env`, inside its own `routes`.
 */
export type ModuleShared =
  | AuthService
  | FlagsService
  | PairingRepository
  | PlusGate
  | PlusService
  | PaymentsConfig
  | MediaStore
  | Metrics
  | PartnerPush;

/** What a module does when a pair or an account goes. Its own failures stay inside it. */
export interface ModuleHooks {
  readonly pairEnded: (pairId: PairId, members: ReadonlyArray<UserId>) => Effect.Effect<void>;
  readonly accountDeleted: (userId: UserId, pairs: ReadonlyArray<PairId>) => Effect.Effect<void>;
}

/**
 * One of a module's own D1 tables, declared in `src/modules/<module>-schema.ts`, with the row
 * schema its repository reads; the schema drift test checks each.
 */
export interface ModuleTable {
  readonly name: string;
  readonly table: SQLiteTable;
  readonly row: { readonly fields: Readonly<Record<string, Schema.Top>> };
}

/** A feature module as the Worker sees it (docs/modules.md). */
export interface PlatformModule {
  /** Kebab-case; the same as its contracts' key. */
  readonly key: string;
  /** Its flags, added to the registry. Kept after the module ends, so a key is never reused. */
  readonly flags: ReadonlyArray<ExperimentSpec>;
  readonly tables: ReadonlyArray<ModuleTable>;
  readonly routes: (
    env: WorkerEnv,
  ) => Layer.Layer<never, never, ModuleShared | HttpRouter.HttpRouter>;
  readonly hooks: (env: WorkerEnv) => ModuleHooks;
}

/** The platform's registration point: one line per module. */
export const featureModules: ReadonlyArray<PlatformModule> = [tiersModule];

/** The core registry and every module's flags; a key used twice fails at start-up. */
export const experimentsWith = (
  core: ReadonlyArray<Experiment>,
  modules: ReadonlyArray<PlatformModule>,
): ReadonlyArray<Experiment> => {
  const added = defineExperiments(modules.flatMap((module) => module.flags));
  const keys = new Set(core.map(({ key }) => key));
  for (const { key } of added) {
    if (keys.has(key)) throw new Error(`the flag ${key} is registered twice`);
  }
  return [...core, ...added];
};

export const allExperiments: ReadonlyArray<Experiment> = experimentsWith(registry, featureModules);

/** Every module's routes, merged; nothing when no module is registered. */
export const moduleRoutes = (
  env: WorkerEnv,
  modules: ReadonlyArray<PlatformModule> = featureModules,
): Layer.Layer<never, never, ModuleShared | HttpRouter.HttpRouter> =>
  modules.reduce<Layer.Layer<never, never, ModuleShared | HttpRouter.HttpRouter>>(
    (merged, module) => Layer.merge(merged, module.routes(env)),
    Layer.empty,
  );

/**
 * Runs each module's hook in turn. A module that fails is logged with its key and the others still
 * run: an ending pair or a deleted account never waits on one module.
 */
export const FeatureHooksLive = (
  env: WorkerEnv,
  modules: ReadonlyArray<PlatformModule> = featureModules,
): Layer.Layer<FeatureHooks> => {
  const each = (run: (module: PlatformModule, hooks: ModuleHooks) => Effect.Effect<void>) =>
    Effect.forEach(
      modules,
      (module) =>
        run(module, module.hooks(env)).pipe(
          Effect.catchCause((cause) =>
            Effect.logError("feature module hook failed", { module: module.key, cause }),
          ),
        ),
      { discard: true },
    );
  return Layer.succeed(FeatureHooks, {
    pairEnded: (pairId, members) => each((_, hooks) => hooks.pairEnded(pairId, members)),
    accountDeleted: (userId, pairs) => each((_, hooks) => hooks.accountDeleted(userId, pairs)),
  });
};
