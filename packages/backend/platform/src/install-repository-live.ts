import { asc } from "drizzle-orm";
import { Effect, Layer, Schema } from "effect";
import { InstallRepository, StoredInstall } from "@billet/backend-metrics/install-repository";
import { MetricsUnavailable } from "@billet/backend-metrics/metrics-error";
import { openDirectoryDatabase, type DirectoryDatabase } from "./directory-database.ts";
import { appInstalls } from "./directory-schema.ts";
import { spanMethods } from "@billet/backend-observability/span-methods";

// A storage error can quote bound values, so nothing from it survives this label.
const guarded = <A, E>(effect: Effect.Effect<A, E>) =>
  Effect.mapError(
    effect,
    (cause) => new MetricsUnavailable({ reason: "directory-unavailable", cause }),
  );

const decodeInstalls = Schema.decodeUnknownEffect(Schema.Array(StoredInstall));

const makeInstallRepository = (db: DirectoryDatabase): InstallRepository["Service"] =>
  InstallRepository.of(
    spanMethods("InstallRepository", {
      recordInstall: (install) =>
        guarded(db.insert(appInstalls).values(install).onConflictDoNothing()).pipe(Effect.asVoid),
      installs: guarded(
        db
          .select()
          .from(appInstalls)
          .orderBy(asc(appInstalls.at))
          .pipe(Effect.flatMap(decodeInstalls)),
      ),
    }),
  );

/** Build it once per request, as `openDirectoryDatabase` asks. */
export const InstallRepositoryLive = (binding: D1Database): Layer.Layer<InstallRepository> =>
  Layer.effect(
    InstallRepository,
    Effect.map(openDirectoryDatabase(binding), makeInstallRepository),
  );
