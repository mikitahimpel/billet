import { Effect, Layer, Schema } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { LiveVariants } from "@billet/backend-flows/flow-store";
import { FlowInvalid } from "@billet/backend-flows/flows-error";
import { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import { FlowVersion } from "@billet/contracts-flows/web-api";
import { CurrentAdmin } from "./admin-routes.ts";

/** The Web flows page's paths (docs/web-flows.md#the-admin-editor). */
export const flowsAdminApi = {
  flows: "/admin/api/flows",
  flow: "/admin/api/flows/:slug",
  /** The definition the editor opens, for the preview frame. */
  draft: "/admin/api/flows/:slug/draft",
  publish: "/admin/api/flows/:slug/publish",
  rollback: "/admin/api/flows/:slug/rollback",
  live: "/admin/api/flows/:slug/live",
  version: "/admin/api/flows/:slug/versions/:version",
  counts: "/admin/api/flows/:slug/counts",
  history: "/admin/api/flow-history",
} as const;

/** Long enough to say which field is wrong, short enough for the panel's error line. */
const MESSAGE_MAX = 600;

const respondJson = (body: unknown, status = 200) =>
  HttpServerResponse.text(
    JSON.stringify(body, (_, value: unknown) => value ?? null),
    { status, contentType: "application/json", headers: { "cache-control": "no-store" } },
  );

const tagOf = (error: unknown) =>
  typeof error === "object" && error !== null && "_tag" in error ? String(error._tag) : "";

/** Every failure as a fixed JSON answer that says why; nothing from storage reaches the page. */
const guarded = <R>(effect: Effect.Effect<HttpServerResponse.HttpServerResponse, unknown, R>) =>
  effect.pipe(
    Effect.catch((error: unknown) => {
      switch (tagOf(error)) {
        case "FlowConflict":
          return Effect.succeed(
            respondJson(
              {
                error: "conflict",
                message: "Someone else changed this flow. Reload it to see their change.",
                current: (error as { current: number }).current,
              },
              409,
            ),
          );
        case "FlowExists":
          return Effect.succeed(
            respondJson({ error: "exists", message: "A flow with this slug exists already." }, 409),
          );
        case "FlowNotFound":
          return Effect.succeed(
            respondJson({ error: "not-found", message: "No such flow or version." }, 404),
          );
        case "FlowInvalid":
          return Effect.succeed(
            respondJson({ error: "invalid", message: (error as FlowInvalid).message }, 400),
          );
        case "FlowHasProblems":
          return Effect.succeed(
            respondJson(
              {
                error: "problems",
                message: "Fix the problems listed before publishing.",
                problems: (error as { problems: unknown }).problems,
              },
              400,
            ),
          );
        case "SchemaError":
        case "HttpServerError":
          return Effect.succeed(
            respondJson(
              { error: "invalid", message: "The request is not in the expected shape." },
              400,
            ),
          );
        default:
          return Effect.logError("admin flows request failed", error).pipe(
            Effect.as(
              respondJson({ error: "unavailable", message: "Try again in a moment." }, 503),
            ),
          );
      }
    }),
  );

/** A definition that does not decode is answered with what the Schema says, for the editor. */
const decodeFlow = (definition: unknown) =>
  Schema.decodeUnknownEffect(Flow)(definition).pipe(
    Effect.mapError(
      (error) =>
        new FlowInvalid({
          message: `The flow does not fit its schema: ${error.message}`.slice(0, MESSAGE_MAX),
        }),
    ),
  );

const SlugParams = Schema.Struct({ slug: FlowSlug });
const VersionParams = Schema.Struct({
  slug: FlowSlug,
  version: Schema.NumberFromString.pipe(Schema.decodeTo(FlowVersion)),
});
const Revision = Schema.Int.check(Schema.isGreaterThanOrEqualTo(1));
const CreateBody = Schema.Struct({ title: Schema.String, definition: Schema.Unknown });
const SaveBody = Schema.Struct({
  title: Schema.String,
  definition: Schema.Unknown,
  expectedRevision: Revision,
});
const PublishBody = Schema.Struct({ expectedRevision: Revision });
const RollbackBody = Schema.Struct({ version: FlowVersion, expectedRevision: Revision });
const LiveBody = Schema.Struct({ live: LiveVariants, expectedRevision: Revision });
const CountsQuery = Schema.Struct({
  days: Schema.optional(Schema.Literals(["7", "30", "90"])),
});
const HistoryQuery = Schema.Struct({
  slug: Schema.optional(FlowSlug),
  limit: Schema.optional(
    Schema.NumberFromString.check(Schema.isBetween({ minimum: 1, maximum: 500 })),
  ),
});

const DEFAULT_DAYS = 30;
const DEFAULT_HISTORY = 100;

/** Every write is saved under the Access email and logged in `flow_changes`. */
export const FlowsAdminRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const editor = yield* FlowEditor;
    const admin = yield* CurrentAdmin;

    yield* router.add(
      "GET",
      flowsAdminApi.flows,
      Effect.map(editor.list, (flows) => respondJson({ flows })).pipe(guarded),
    );

    yield* router.add(
      "POST",
      flowsAdminApi.flows,
      Effect.gen(function* () {
        const body = yield* HttpServerRequest.schemaBodyJson(CreateBody);
        const definition = yield* decodeFlow(body.definition);
        const made = yield* editor.create({ title: body.title, definition, by: admin.email });
        return respondJson(made, 201);
      }).pipe(guarded),
    );

    yield* router.add(
      "GET",
      flowsAdminApi.flow,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        return respondJson(yield* editor.detail(slug));
      }).pipe(guarded),
    );

    yield* router.add(
      "GET",
      flowsAdminApi.draft,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const { draft } = yield* editor.detail(slug);
        return respondJson(Schema.encodeSync(Flow)(draft.definition));
      }).pipe(guarded),
    );

    yield* router.add(
      "PUT",
      flowsAdminApi.draft,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const body = yield* HttpServerRequest.schemaBodyJson(SaveBody);
        const definition = yield* decodeFlow(body.definition);
        const saved = yield* editor.saveDraft({
          slug,
          title: body.title,
          definition,
          expectedRevision: body.expectedRevision,
          by: admin.email,
        });
        return respondJson(saved);
      }).pipe(guarded),
    );

    yield* router.add(
      "POST",
      flowsAdminApi.publish,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const { expectedRevision } = yield* HttpServerRequest.schemaBodyJson(PublishBody);
        return respondJson(yield* editor.publish({ slug, expectedRevision, by: admin.email }));
      }).pipe(guarded),
    );

    yield* router.add(
      "POST",
      flowsAdminApi.rollback,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const { version, expectedRevision } = yield* HttpServerRequest.schemaBodyJson(RollbackBody);
        return respondJson(
          yield* editor.rollback({ slug, version, expectedRevision, by: admin.email }),
        );
      }).pipe(guarded),
    );

    yield* router.add(
      "PUT",
      flowsAdminApi.live,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const { live, expectedRevision } = yield* HttpServerRequest.schemaBodyJson(LiveBody);
        return respondJson(
          yield* editor.setVariants({ slug, live, expectedRevision, by: admin.email }),
        );
      }).pipe(guarded),
    );

    yield* router.add(
      "GET",
      flowsAdminApi.version,
      Effect.gen(function* () {
        const { slug, version } = yield* HttpRouter.schemaPathParams(VersionParams);
        const stored = yield* editor.version(slug, version);
        return respondJson({ ...stored, definition: Schema.encodeSync(Flow)(stored.definition) });
      }).pipe(guarded),
    );

    yield* router.add(
      "GET",
      flowsAdminApi.counts,
      Effect.gen(function* () {
        const { slug } = yield* HttpRouter.schemaPathParams(SlugParams);
        const { days } = yield* HttpServerRequest.schemaSearchParams(CountsQuery);
        return respondJson(
          yield* editor.counts(slug, days === undefined ? DEFAULT_DAYS : Number(days)),
        );
      }).pipe(guarded),
    );

    yield* router.add(
      "GET",
      flowsAdminApi.history,
      Effect.gen(function* () {
        const { slug, limit } = yield* HttpServerRequest.schemaSearchParams(HistoryQuery);
        return respondJson({ changes: yield* editor.history(slug, limit ?? DEFAULT_HISTORY) });
      }).pipe(guarded),
    );
  }),
).pipe(Layer.orDie);
