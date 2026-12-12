import { Clock, Context, Data, Effect, Layer, Schema } from "effect";
import { Digest } from "effect/crypto";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { FunnelDefinition } from "@billet/contracts-admin-api/funnel";
import { FlagConfig, type FlagChangeAction } from "@billet/contracts-domain/flag-config";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { AppStatus } from "@billet/contracts-http-api/status";
import { Experiments } from "@billet/backend-flags/experiments";
import { applyConfig, configOf } from "@billet/backend-flags/flag-config";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { utcDay } from "@billet/backend-metrics/metrics";
import {
  ShopArt,
  shopArtContentType,
  shopArtMaxBytes,
  shopArtTypeOf,
} from "@billet/backend-shop/shop-art";
import { ShopStore } from "@billet/backend-shop/shop-store";
import { shopItemProblem } from "@billet/backend-shop/shop-validate";
import type { AdminIdentity } from "./access.ts";
import { AdminData } from "./admin-data.ts";
import { buildAppEvents } from "./admin-app-events.ts";
import { flagItemOf } from "./admin-read-api-live.ts";
import { AppStatusStore } from "./app-status-store.ts";
import { FunnelStore } from "./funnel-store.ts";

/** Who is using the panel, as Cloudflare Access verified them. Every change is logged under it. */
export class CurrentAdmin extends Context.Service<CurrentAdmin, AdminIdentity>()(
  "@billet/backend-admin/CurrentAdmin",
) {}

/** The Alchemy stage (`dev`, `prod`), shown in the top bar so no change hits the wrong one. */
export class PanelEnvironment extends Context.Service<
  PanelEnvironment,
  { readonly name: string }
>()("@billet/backend-admin/PanelEnvironment") {}

/** The panel's routes outside the read API (`@billet/contracts-admin-api/admin-read-api`). */
export const adminApi = {
  me: "/admin/api/me",
  appEvents: "/admin/api/app-events",
  funnels: "/admin/api/funnels",
  savedFunnel: "/admin/api/funnels/:id",
  flag: "/admin/api/flags/:key",
  experimentAction: "/admin/api/experiments/:key/:action",
  pairOverride: "/admin/api/pairs/:pairId/overrides/:key",
  status: "/admin/api/status",
  reports: "/admin/api/reports",
  shopItems: "/admin/api/shop-items",
  shopItem: "/admin/api/shop-items/:id",
  shopOrder: "/admin/api/shop-order",
  shopArt: "/admin/api/shop-art",
} as const;

// Absent values go out as `null`, so the page never has to tell `undefined` from a missing field.
const respondJson = (body: unknown, status = 200) =>
  HttpServerResponse.text(
    JSON.stringify(body, (_, value: unknown) => value ?? null),
    {
      status,
      contentType: "application/json",
      headers: { "cache-control": "no-store" },
    },
  );

const fail = (status: number, error: string, extra: Record<string, unknown> = {}) =>
  Effect.succeed(respondJson({ error, ...extra }, status));

/** Turns every failure into a fixed JSON answer. Nothing from a storage error reaches the page. */
const guarded = <R>(effect: Effect.Effect<HttpServerResponse.HttpServerResponse, unknown, R>) =>
  effect.pipe(
    Effect.catch((error: unknown) => {
      const tag =
        typeof error === "object" && error !== null && "_tag" in error
          ? String((error as { _tag: unknown })._tag)
          : "";
      switch (tag) {
        case "FlagConfigConflict":
        case "AppStatusConflict":
          return fail(409, "conflict", { current: (error as { current: number }).current });
        case "SchemaError":
        case "HttpServerError":
          return fail(400, "invalid", { message: "The request is not in the expected shape." });
        case "ShopItemConflict":
          return fail(409, "conflict", { current: (error as { current: number }).current });
        case "ShopItemExists":
          return fail(409, "exists");
        case "ShopItemNotFound":
        case "NotFound":
          return fail(404, "not-found");
        case "InvalidShopItem":
          return fail(400, "invalid", { message: (error as { message: string }).message });
        default:
          return Effect.logError("admin request failed", error).pipe(
            Effect.andThen(fail(503, "unavailable")),
          );
      }
    }),
  );

class NotFound extends Data.TaggedError("NotFound")<{}> {}

/** A catalog entry that breaks a rule of `shopItemProblem`; `message` says which. */
class InvalidShopItem extends Data.TaggedError("InvalidShopItem")<{ readonly message: string }> {}

const ShopItemBody = Schema.Struct({ item: ShopCatalogItem, active: Schema.Boolean });
const SaveShopItemBody = Schema.Struct({
  item: ShopCatalogItem,
  active: Schema.Boolean,
  expectedVersion: Schema.Int,
});
const ShopOrderBody = Schema.Struct({
  ids: Schema.Array(Schema.String).check(Schema.isMaxLength(500)),
});
const ShopItemParams = Schema.Struct({ id: Schema.String });

const SaveBody = Schema.Struct({ config: FlagConfig, expectedVersion: Schema.Int });
const StatusBody = Schema.Struct({ status: AppStatus, expectedVersion: Schema.Int });
const RangeQuery = Schema.Struct({
  days: Schema.optional(Schema.Literals(["7", "30", "90"])),
});
const SaveFunnelBody = Schema.Struct({
  name: Schema.String.check(Schema.isTrimmed(), Schema.isMinLength(1), Schema.isMaxLength(80)),
  definition: FunnelDefinition,
});
const FunnelParams = Schema.Struct({
  id: Schema.String.check(Schema.isPattern(/^[0-9a-f-]{36}$/)),
});
const ActionBody = Schema.Struct({ expectedVersion: Schema.Int });
const OverrideBody = Schema.Struct({ variant: VariantId });
const KeyParams = Schema.Struct({ key: ExperimentKey });
const ActionParams = Schema.Struct({
  key: ExperimentKey,
  action: Schema.Literals(["start", "stop", "kill", "unkill"]),
});
const PairKeyParams = Schema.Struct({ pairId: PairId, key: ExperimentKey });
const PurchasesQuery = Schema.Struct({
  limit: Schema.optional(
    Schema.NumberFromString.check(Schema.isBetween({ minimum: 1, maximum: 1000 })),
  ),
});

const transitions: Record<
  "start" | "stop" | "kill" | "unkill",
  (config: FlagConfig) => FlagConfig
> = {
  start: (config) => ({ ...config, status: "running" }),
  stop: (config) => ({ ...config, status: "stopped" }),
  kill: (config) => ({ ...config, killed: true }),
  unkill: (config) => ({ ...config, killed: false }),
};

const panelReads = Effect.gen(function* () {
  const data = yield* AdminData;

  const appEvents = Effect.gen(function* () {
    const { days } = yield* HttpServerRequest.schemaSearchParams(RangeQuery);
    return respondJson(
      buildAppEvents(
        yield* data.events,
        utcDay(yield* Clock.currentTimeMillis),
        Number(days ?? 30),
        yield* data.details,
        yield* data.installs,
      ),
    );
  }).pipe(guarded);

  // Read-only: acting on a report (blocking, deleting an account) happens outside the panel.
  const reports = Effect.gen(function* () {
    const { limit } = yield* HttpServerRequest.schemaSearchParams(PurchasesQuery);
    return respondJson(yield* data.reports(limit ?? 200));
  }).pipe(guarded);

  return { appEvents, reports };
});

/**
 * Needs `CurrentAdmin`, which only the Access check provides (`admin-fetch` in the platform).
 */
export const AdminRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const reads = yield* panelReads;
    const flags = yield* FlagsService;
    const configs = yield* FlagConfigRepository;
    const registry = yield* Experiments;
    const appStatus = yield* AppStatusStore;
    const funnelStore = yield* FunnelStore;
    const shop = yield* ShopStore;
    const admin = yield* CurrentAdmin;
    const art = yield* ShopArt;
    const digest = yield* Digest.Digest;
    const environment = yield* PanelEnvironment;

    const entryOf = (key: ExperimentKey) => {
      const entry = registry.find((candidate) => candidate.key === key);
      return entry === undefined ? Effect.fail(new NotFound()) : Effect.succeed(entry);
    };

    const save = (
      key: ExperimentKey,
      config: FlagConfig,
      expectedVersion: number,
      action: FlagChangeAction,
    ) =>
      Effect.gen(function* () {
        const entry = yield* entryOf(key);
        const applied = applyConfig(entry, config);
        if ("error" in applied)
          return respondJson({ error: "invalid", message: applied.error }, 400);
        const { email } = admin;
        const saved = yield* configs.save({
          key,
          config,
          expectedVersion,
          action,
          by: email,
          at: yield* Clock.currentTimeMillis,
        });
        return respondJson(flagItemOf(entry, applied.experiment, saved));
      });

    yield* router.add(
      "GET",
      adminApi.me,
      Effect.sync(() => respondJson({ email: admin.email, environment: environment.name })),
    );
    yield* router.add("GET", adminApi.appEvents, reads.appEvents);

    // A saved funnel is a definition and a name, never a count. Saved with the Access email.
    yield* router.add(
      "POST",
      adminApi.funnels,
      Effect.gen(function* () {
        const body = yield* HttpServerRequest.schemaBodyJson(SaveFunnelBody);
        const saved = {
          id: crypto.randomUUID(),
          name: body.name,
          definition: body.definition,
          createdAt: yield* Clock.currentTimeMillis,
          createdBy: admin.email,
        };
        yield* funnelStore.save(saved);
        return respondJson(saved, 201);
      }).pipe(guarded),
    );
    yield* router.add(
      "DELETE",
      adminApi.savedFunnel,
      Effect.gen(function* () {
        const { id } = yield* HttpRouter.schemaPathParams(FunnelParams);
        if (!(yield* funnelStore.remove(id))) return yield* new NotFound();
        return HttpServerResponse.empty({ status: 204 });
      }).pipe(guarded),
    );
    yield* router.add("GET", adminApi.reports, reads.reports);

    // An item is never deleted (its id stays once sold), only made inactive: hidden from the shop,
    // still owned by every pair that bought it. Each save is kept in the history.
    const checkedItem = (item: ShopCatalogItem) => {
      const problem = shopItemProblem(item);
      return problem === undefined
        ? Effect.void
        : Effect.fail(new InvalidShopItem({ message: problem }));
    };
    yield* router.add(
      "POST",
      adminApi.shopItems,
      Effect.gen(function* () {
        const { item, active } = yield* HttpServerRequest.schemaBodyJson(ShopItemBody);
        yield* checkedItem(item);
        const made = yield* shop.create({
          item,
          active,
          by: admin.email,
          at: yield* Clock.currentTimeMillis,
        });
        return respondJson(made, 201);
      }).pipe(guarded),
    );
    yield* router.add(
      "PUT",
      adminApi.shopItem,
      Effect.gen(function* () {
        const { id } = yield* HttpRouter.schemaPathParams(ShopItemParams);
        const body = yield* HttpServerRequest.schemaBodyJson(SaveShopItemBody);
        if (body.item.id !== id) {
          return respondJson({ error: "invalid", message: "An item's id never changes." }, 400);
        }
        yield* checkedItem(body.item);
        const saved = yield* shop.update({
          item: body.item,
          active: body.active,
          expectedVersion: body.expectedVersion,
          by: admin.email,
          at: yield* Clock.currentTimeMillis,
        });
        return respondJson(saved);
      }).pipe(guarded),
    );
    yield* router.add(
      "PUT",
      adminApi.shopOrder,
      Effect.gen(function* () {
        const { ids } = yield* HttpServerRequest.schemaBodyJson(ShopOrderBody);
        const items = yield* shop.reorder(ids, admin.email, yield* Clock.currentTimeMillis);
        return respondJson({ items });
      }).pipe(guarded),
    );
    // A picture for an item: WebP, PNG or JPEG of at most 1 MiB, kept under a hash of its bytes.
    yield* router.add(
      "POST",
      adminApi.shopArt,
      Effect.gen(function* () {
        const request = yield* HttpServerRequest.HttpServerRequest;
        const declared = Number(request.headers["content-length"] ?? "0");
        if (declared > shopArtMaxBytes) {
          return respondJson({ error: "invalid", message: "The picture is over 1 MiB." }, 413);
        }
        const bytes = new Uint8Array(yield* request.arrayBuffer);
        const type = shopArtTypeOf(bytes);
        if (type === undefined || bytes.length === 0 || bytes.length > shopArtMaxBytes) {
          return respondJson(
            { error: "invalid", message: "Send a WebP, PNG or JPEG of at most 1 MiB." },
            400,
          );
        }
        const hash = yield* digest.digestHex(Digest.sha256, bytes).pipe(Effect.orDie);
        const key = `${hash.slice(0, 16)}.${type}`;
        yield* art.put(key, bytes, shopArtContentType[type]);
        return respondJson({ key }, 201);
      }).pipe(guarded),
    );

    // Maintenance, the minimum build and the notice. Saved whole, with the version read, so two
    // tabs can't overwrite each other unseen; every save is kept in the history with the email.
    yield* router.add(
      "PUT",
      adminApi.status,
      Effect.gen(function* () {
        const body = yield* HttpServerRequest.schemaBodyJson(StatusBody);
        const saved = yield* appStatus.save({
          status: body.status,
          expectedVersion: body.expectedVersion,
          by: admin.email,
          at: yield* Clock.currentTimeMillis,
        });
        return respondJson(saved);
      }).pipe(guarded),
    );

    yield* router.add(
      "PUT",
      adminApi.flag,
      Effect.gen(function* () {
        const { key } = yield* HttpRouter.schemaPathParams(KeyParams);
        const body = yield* HttpServerRequest.schemaBodyJson(SaveBody);
        return yield* save(key, body.config, body.expectedVersion, "edit");
      }).pipe(guarded),
    );

    yield* router.add(
      "POST",
      adminApi.experimentAction,
      Effect.gen(function* () {
        const { key, action } = yield* HttpRouter.schemaPathParams(ActionParams);
        const { expectedVersion } = yield* HttpServerRequest.schemaBodyJson(ActionBody);
        const current = (yield* flags.current).find((experiment) => experiment.key === key);
        if (current === undefined) return yield* new NotFound();
        return yield* save(key, transitions[action](configOf(current)), expectedVersion, action);
      }).pipe(guarded),
    );

    yield* router.add(
      "PUT",
      adminApi.pairOverride,
      Effect.gen(function* () {
        const { pairId, key } = yield* HttpRouter.schemaPathParams(PairKeyParams);
        const { variant } = yield* HttpServerRequest.schemaBodyJson(OverrideBody);
        const entry = yield* entryOf(key);
        if (!entry.variants.some(({ id }) => id === variant)) {
          return respondJson(
            { error: "invalid", message: `${key} has no variant ${variant}` },
            400,
          );
        }
        const { email } = admin;
        yield* configs.setOverride({
          pairId,
          experimentKey: key,
          variant,
          setAt: yield* Clock.currentTimeMillis,
          setBy: email,
        });
        return HttpServerResponse.empty({ status: 204 });
      }).pipe(guarded),
    );

    yield* router.add(
      "DELETE",
      adminApi.pairOverride,
      Effect.gen(function* () {
        const { pairId, key } = yield* HttpRouter.schemaPathParams(PairKeyParams);
        yield* entryOf(key);
        const { email } = admin;
        yield* configs.clearOverride({
          pairId,
          experimentKey: key,
          by: email,
          at: yield* Clock.currentTimeMillis,
        });
        return HttpServerResponse.empty({ status: 204 });
      }).pipe(guarded),
    );
  }),
).pipe(Layer.orDie);
