import { Clock, Context, Effect, Layer, Schema } from "effect";
import { Digest } from "effect/crypto";
import { HttpServer } from "effect/http";
import { HttpApiBuilder } from "effect/http-api";
import { AdminPanelApi } from "@billet/contracts-admin-api/admin-panel-api";
import {
  Conflict,
  Exists,
  NotFound,
  Refused,
  TooLarge,
  Unavailable,
} from "@billet/contracts-admin-api/errors";
import { FlowHasProblems } from "@billet/contracts-admin-api/flows";
import { panelApiPrefix } from "@billet/contracts-admin-api/admin-read-api";
import type { FlagChangeAction, FlagConfig } from "@billet/contracts-domain/flag-config";
import type { ExperimentKey } from "@billet/contracts-domain/flags";
import type { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { Flow } from "@billet/contracts-flows/flow";
import { Experiments } from "@billet/backend-flags/experiments";
import { applyConfig, configOf } from "@billet/backend-flags/flag-config";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { utcDay } from "@billet/backend-metrics/metrics";
import { ReviewService } from "@billet/backend-review/review-service";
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
import { flagItemOf, prefixedRouter, RefuseMisshapenRequests } from "./admin-read-api-live.ts";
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

const DEFAULT_EVENT_DAYS = 30;
const DEFAULT_REPORTS_LIMIT = 200;
const DEFAULT_FLOW_DAYS = 30;
const DEFAULT_FLOW_HISTORY = 100;
/** Long enough to say which field is wrong, short enough for the panel's error line. */
const MESSAGE_MAX = 600;

type ContractError =
  | NotFound
  | Refused
  | Conflict
  | Exists
  | TooLarge
  | FlowHasProblems
  | Unavailable;

const isContractError = (error: unknown): error is ContractError =>
  error instanceof NotFound ||
  error instanceof Refused ||
  error instanceof Conflict ||
  error instanceof Exists ||
  error instanceof TooLarge ||
  error instanceof FlowHasProblems ||
  error instanceof Unavailable;

type Tagged<Tag extends string> = { readonly _tag: Tag };

/** What `asContractError` turns each store failure into; the rest are a 503. */
type AsContract<E> = E extends ContractError
  ? E
  : E extends Tagged<
        "FlagConfigConflict" | "AppStatusConflict" | "ShopItemConflict" | "FlowConflict"
      >
    ? Conflict
    : E extends Tagged<"ShopItemExists" | "FlowExists">
      ? Exists
      : E extends Tagged<"ShopItemNotFound" | "FlowNotFound">
        ? NotFound
        : E extends Tagged<"FlowInvalid">
          ? Refused
          : E extends Tagged<"FlowHasProblems">
            ? FlowHasProblems
            : Unavailable;

const fieldOf = <A>(error: object, field: string): A => (error as Record<string, A>)[field] as A;

const asContractError = (error: unknown): Effect.Effect<never, ContractError> => {
  if (isContractError(error)) return Effect.fail(error);
  const tag =
    typeof error === "object" && error !== null && "_tag" in error ? String(error._tag) : "";
  switch (tag) {
    case "FlagConfigConflict":
    case "AppStatusConflict":
    case "ShopItemConflict":
    case "FlowConflict":
      return Effect.fail(new Conflict({ current: fieldOf<number>(error as object, "current") }));
    case "ShopItemExists":
      return Effect.fail(new Exists({ message: "An item with this id exists already." }));
    case "FlowExists":
      return Effect.fail(new Exists({ message: "A flow with this slug exists already." }));
    case "ShopItemNotFound":
    case "FlowNotFound":
      return Effect.fail(new NotFound());
    case "FlowInvalid":
      return Effect.fail(new Refused({ message: fieldOf<string>(error as object, "message") }));
    case "FlowHasProblems":
      return Effect.fail(
        new FlowHasProblems({
          message: "Fix the problems listed before publishing.",
          problems: fieldOf(error as object, "problems"),
        }),
      );
    default:
      return Effect.logError("admin request failed", error).pipe(
        Effect.andThen(Effect.fail(new Unavailable())),
      );
  }
};

// The cast states what `asContractError` does case by case, which the compiler can't follow.
const handled = <A, E, R>(effect: Effect.Effect<A, E, R>) =>
  effect.pipe(Effect.catch(asContractError)) as Effect.Effect<A, AsContract<E>, R>;

const now = Clock.currentTimeMillis;

const Session = HttpApiBuilder.group(
  AdminPanelApi,
  "session",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const environment = yield* PanelEnvironment;
    return handlers.handleAll({
      me: () => Effect.succeed({ email: admin.email, environment: environment.name }),
    });
  }),
);

const Insights = HttpApiBuilder.group(
  AdminPanelApi,
  "insights",
  Effect.fn(function* (handlers) {
    const data = yield* AdminData;
    return handlers.handleAll({
      appEvents: ({ query }) =>
        Effect.gen(function* () {
          return buildAppEvents(
            yield* data.events,
            utcDay(yield* now),
            Number(query.days ?? DEFAULT_EVENT_DAYS),
            yield* data.details,
            yield* data.installs,
          );
        }).pipe(handled),
      // Read-only: acting on a report (blocking, deleting an account) happens outside the panel.
      reports: ({ query }) => data.reports(query.limit ?? DEFAULT_REPORTS_LIMIT).pipe(handled),
    });
  }),
);

const transitions: Record<
  "start" | "stop" | "kill" | "unkill",
  (config: FlagConfig) => FlagConfig
> = {
  start: (config) => ({ ...config, status: "running" }),
  stop: (config) => ({ ...config, status: "stopped" }),
  kill: (config) => ({ ...config, killed: true }),
  unkill: (config) => ({ ...config, killed: false }),
};

const FlagWrites = HttpApiBuilder.group(
  AdminPanelApi,
  "flagWrites",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const flags = yield* FlagsService;
    const configs = yield* FlagConfigRepository;
    const registry = yield* Experiments;

    const entryOf = (key: ExperimentKey) => {
      const entry = registry.find((candidate) => candidate.key === key);
      return entry === undefined ? Effect.fail(new NotFound()) : Effect.succeed(entry);
    };

    const save = Effect.fn(function* (
      key: ExperimentKey,
      config: FlagConfig,
      expectedVersion: number,
      action: FlagChangeAction,
    ) {
      const entry = yield* entryOf(key);
      const applied = applyConfig(entry, config);
      if ("error" in applied) return yield* new Refused({ message: applied.error });
      const saved = yield* configs.save({
        key,
        config,
        expectedVersion,
        action,
        by: admin.email,
        at: yield* now,
      });
      return flagItemOf(entry, applied.experiment, saved);
    });

    return handlers.handleAll({
      saveFlag: ({ params, payload }) =>
        save(params.key, payload.config, payload.expectedVersion, "edit").pipe(handled),
      experimentAction: ({ params: { key, action }, payload }) =>
        Effect.gen(function* () {
          const current = (yield* flags.current).find((experiment) => experiment.key === key);
          if (current === undefined) return yield* new NotFound();
          const config = transitions[action](configOf(current));
          return yield* save(key, config, payload.expectedVersion, action);
        }).pipe(handled),
      setOverride: ({ params: { pairId, key }, payload: { variant } }) =>
        Effect.gen(function* () {
          const entry = yield* entryOf(key);
          if (!entry.variants.some(({ id }) => id === variant)) {
            return yield* new Refused({ message: `${key} has no variant ${variant}` });
          }
          yield* configs.setOverride({
            pairId,
            experimentKey: key,
            variant,
            setAt: yield* now,
            setBy: admin.email,
          });
        }).pipe(handled),
      clearOverride: ({ params: { pairId, key } }) =>
        Effect.gen(function* () {
          yield* entryOf(key);
          yield* configs.clearOverride({
            pairId,
            experimentKey: key,
            by: admin.email,
            at: yield* now,
          });
        }).pipe(handled),
    });
  }),
);

const FunnelWrites = HttpApiBuilder.group(
  AdminPanelApi,
  "funnelWrites",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const funnelStore = yield* FunnelStore;
    return handlers.handleAll({
      // A saved funnel is a definition and a name, never a count.
      saveFunnel: ({ payload }) =>
        Effect.gen(function* () {
          const saved = {
            id: crypto.randomUUID(),
            name: payload.name,
            definition: payload.definition,
            createdAt: yield* now,
            createdBy: admin.email,
          };
          yield* funnelStore.save(saved);
          return saved;
        }).pipe(handled),
      deleteFunnel: ({ params: { id } }) =>
        Effect.gen(function* () {
          if (!(yield* funnelStore.remove(id))) return yield* new NotFound();
        }).pipe(handled),
    });
  }),
);

const StatusWrites = HttpApiBuilder.group(
  AdminPanelApi,
  "statusWrites",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const appStatus = yield* AppStatusStore;
    return handlers.handleAll({
      // Saved whole against the version read, so two tabs can't overwrite each other unseen.
      saveStatus: ({ payload }) =>
        Effect.gen(function* () {
          return yield* appStatus.save({
            status: payload.status,
            expectedVersion: payload.expectedVersion,
            by: admin.email,
            at: yield* now,
          });
        }).pipe(handled),
    });
  }),
);

const checkedItem = (item: ShopCatalogItem) => {
  const problem = shopItemProblem(item);
  return problem === undefined ? Effect.void : Effect.fail(new Refused({ message: problem }));
};

const ShopWrites = HttpApiBuilder.group(
  AdminPanelApi,
  "shopWrites",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const shop = yield* ShopStore;
    const art = yield* ShopArt;
    const digest = yield* Digest.Digest;
    return handlers.handleAll({
      // An item is never deleted (its id stays once sold), only made inactive.
      createItem: ({ payload: { item, active } }) =>
        Effect.gen(function* () {
          yield* checkedItem(item);
          return yield* shop.create({ item, active, by: admin.email, at: yield* now });
        }).pipe(handled),
      saveItem: ({ params: { id }, payload }) =>
        Effect.gen(function* () {
          if (payload.item.id !== id) {
            return yield* new Refused({ message: "An item's id never changes." });
          }
          yield* checkedItem(payload.item);
          return yield* shop.update({
            item: payload.item,
            active: payload.active,
            expectedVersion: payload.expectedVersion,
            by: admin.email,
            at: yield* now,
          });
        }).pipe(handled),
      order: ({ payload: { ids } }) =>
        Effect.gen(function* () {
          return { items: yield* shop.reorder(ids, admin.email, yield* now) };
        }).pipe(handled),
      // Named by a hash of its bytes, whatever type the browser claimed.
      uploadArt: ({ payload: bytes }) =>
        Effect.gen(function* () {
          if (bytes.length > shopArtMaxBytes) {
            return yield* new TooLarge({ message: "The picture is over 1 MiB." });
          }
          const type = shopArtTypeOf(bytes);
          if (type === undefined || bytes.length === 0) {
            return yield* new Refused({ message: "Send a WebP, PNG or JPEG of at most 1 MiB." });
          }
          const hash = yield* digest.digestHex(Digest.sha256, bytes).pipe(Effect.orDie);
          const key = `${hash.slice(0, 16)}.${type}`;
          yield* art.put(key, bytes, shopArtContentType[type]);
          return { key };
        }).pipe(handled),
    });
  }),
);

/** A definition that doesn't decode is refused with what the Schema says, for the editor. */
const decodeFlow = (definition: unknown) =>
  Schema.decodeUnknownEffect(Flow)(definition).pipe(
    Effect.mapError(
      (error) =>
        new Refused({
          message: `The flow does not fit its schema: ${error.message}`.slice(0, MESSAGE_MAX),
        }),
    ),
  );

const Flows = HttpApiBuilder.group(
  AdminPanelApi,
  "flows",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const editor = yield* FlowEditor;
    const by = admin.email;
    return handlers.handleAll({
      list: () => Effect.map(editor.list, (flows) => ({ flows })).pipe(handled),
      create: ({ payload }) =>
        Effect.gen(function* () {
          const definition = yield* decodeFlow(payload.definition);
          return yield* editor.create({ title: payload.title, definition, by });
        }).pipe(handled),
      detail: ({ params: { slug } }) => editor.detail(slug).pipe(handled),
      draft: ({ params: { slug } }) =>
        Effect.map(editor.detail(slug), ({ draft }) => draft.definition).pipe(handled),
      saveDraft: ({ params: { slug }, payload }) =>
        Effect.gen(function* () {
          const definition = yield* decodeFlow(payload.definition);
          return yield* editor.saveDraft({
            slug,
            title: payload.title,
            definition,
            expectedRevision: payload.expectedRevision,
            by,
          });
        }).pipe(handled),
      publish: ({ params: { slug }, payload: { expectedRevision } }) =>
        editor.publish({ slug, expectedRevision, by }).pipe(handled),
      rollback: ({ params: { slug }, payload: { version, expectedRevision } }) =>
        editor.rollback({ slug, version, expectedRevision, by }).pipe(handled),
      setLive: ({ params: { slug }, payload: { live, expectedRevision } }) =>
        editor.setVariants({ slug, live, expectedRevision, by }).pipe(handled),
      version: ({ params: { slug, version } }) => editor.version(slug, version).pipe(handled),
      counts: ({ params: { slug }, query }) =>
        editor.counts(slug, Number(query.days ?? DEFAULT_FLOW_DAYS)).pipe(handled),
      history: ({ query }) =>
        Effect.map(editor.history(query.slug, query.limit ?? DEFAULT_FLOW_HISTORY), (changes) => ({
          changes,
        })).pipe(handled),
    });
  }),
);

/** A new code appears only in the answer that made it; the status shows its last four symbols. */
const Review = HttpApiBuilder.group(
  AdminPanelApi,
  "review",
  Effect.fn(function* (handlers) {
    const admin = yield* CurrentAdmin;
    const review = yield* ReviewService;
    return handlers.handleAll({
      status: () => review.status.pipe(handled),
      issue: ({ payload: { days } }) => review.issue(admin.email, days).pipe(handled),
      revoke: () => review.revoke(admin.email).pipe(handled),
      wipe: () => review.wipe(admin.email).pipe(handled),
    });
  }),
);

/** Needs `CurrentAdmin`, which only the Access check provides (`admin-fetch` in the platform). */
export const AdminPanelRoutes = Layer.mergeAll(
  HttpApiBuilder.layer(AdminPanelApi).pipe(
    Layer.provide(
      Layer.mergeAll(
        Session,
        Insights,
        FlagWrites,
        FunnelWrites,
        StatusWrites,
        ShopWrites,
        Flows,
        Review,
      ),
    ),
    Layer.provide(HttpServer.layerServices),
    Layer.provide(prefixedRouter(panelApiPrefix)),
  ),
  RefuseMisshapenRequests,
);
