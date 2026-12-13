import { Query } from "@effect/ui";
import { flowsAdminApi } from "@billet/backend-admin/admin-flows-paths";
import { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import { Effect, Option, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson, putJson } from "../ui/admin-http.ts";
import { DayRange } from "../routes.ts";
import { LiveVariant } from "@billet/contracts-flows/live-variants";

/** One row of `GET /admin/api/flows`. */
export const FlowSummary = Schema.Struct({
  slug: FlowSlug,
  title: Schema.String,
  live: Schema.NullOr(Schema.Array(LiveVariant)),
  revision: Schema.Int,
  latest: Schema.Int,
  hasDraft: Schema.Boolean,
  createdAt: Schema.Number,
  createdBy: Schema.String,
  updatedAt: Schema.Number,
  updatedBy: Schema.String,
});
export type FlowSummary = typeof FlowSummary.Type;

export const FlowProblem = Schema.Struct({
  rule: Schema.String,
  step: Schema.NullOr(Schema.String),
  message: Schema.String,
});
export type FlowProblem = typeof FlowProblem.Type;

export const VersionRow = Schema.Struct({
  version: Schema.Int,
  status: Schema.Literals(["draft", "published"]),
  savedAt: Schema.Number,
  savedBy: Schema.String,
});
export type VersionRow = typeof VersionRow.Type;

/** `GET /admin/api/flows/:slug`: the flow, what the editor opens (the draft, or the latest
 * version when there is none, `saved` false) and every version. */
export const FlowDetail = Schema.Struct({
  flow: FlowSummary,
  draft: Schema.Struct({
    definition: Flow,
    saved: Schema.Boolean,
    problems: Schema.Array(FlowProblem),
  }),
  versions: Schema.Array(VersionRow),
});
export type FlowDetail = typeof FlowDetail.Type;

/** A count is null where fewer than 5 visitors did it. */
const Shown = Schema.NullOr(Schema.Number);

export const StepTotals = Schema.Struct({
  version: Schema.Int,
  step: Schema.String,
  events: Schema.Record(Schema.String, Shown),
  options: Schema.Array(Schema.Struct({ option: Schema.String, count: Shown })),
});
export type StepTotals = typeof StepTotals.Type;

export const FlowCounts = Schema.Struct({ days: Schema.Int, steps: Schema.Array(StepTotals) });
export type FlowCounts = typeof FlowCounts.Type;

export const FlowChange = Schema.Struct({
  id: Schema.Number,
  flow: Schema.String,
  at: Schema.Number,
  by: Schema.String,
  action: Schema.String,
  before: Schema.Unknown,
  after: Schema.Unknown,
});
export type FlowChange = typeof FlowChange.Type;

const FlowList = Schema.Struct({ flows: Schema.Array(FlowSummary) });
const ChangeList = Schema.Struct({ changes: Schema.Array(FlowChange) });

/** As many changes as a flow's page reads. */
const HISTORY_LIMIT = 200;

export const FlowsTag = Query.Tag("flows");

const pathOf = (template: string, slug: string) =>
  template.replace(":slug", encodeURIComponent(slug));

export class ListFlows extends Query.Service<ListFlows>()("admin/ListFlows", {
  success: Schema.Array(FlowSummary),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlowsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, flowsAdminApi.flows, FlowList).pipe(Effect.map(({ flows }) => flows));
    }),
  );
}

export class GetFlow extends Query.Service<GetFlow>()("admin/GetFlow", {
  args: { slug: Schema.String },
  success: FlowDetail,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlowsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ slug }) => getJson(client, pathOf(flowsAdminApi.flow, slug), FlowDetail);
    }),
  );
}

export class GetFlowCounts extends Query.Service<GetFlowCounts>()("admin/GetFlowCounts", {
  args: { slug: Schema.String, days: DayRange },
  success: FlowCounts,
  error: AdminApiError,
  staleTime: "1 minute",
  tags: [FlowsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ slug, days }) =>
        getJson(client, `${pathOf(flowsAdminApi.counts, slug)}?days=${days}`, FlowCounts);
    }),
  );
}

export class GetFlowHistory extends Query.Service<GetFlowHistory>()("admin/GetFlowHistory", {
  args: { slug: Schema.String },
  success: Schema.Array(FlowChange),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlowsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ slug }) =>
        getJson(
          client,
          `${flowsAdminApi.history}?slug=${encodeURIComponent(slug)}&limit=${HISTORY_LIMIT}`,
          ChangeList,
        ).pipe(Effect.map(({ changes }) => changes));
    }),
  );
}

/** What a write came back as. `Problems` is a publish the checks refused. */
export const FlowWriteOutcome = Schema.Union([
  Schema.TaggedStruct("Done", { flow: FlowSummary }),
  Schema.TaggedStruct("Conflict", {}),
  Schema.TaggedStruct("Exists", {}),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Problems", { problems: Schema.Array(FlowProblem) }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
export type FlowWriteOutcome = typeof FlowWriteOutcome.Type;

/** The contract's errors: `Exists`, `Conflict`, `Refused`, `FlowHasProblems`, each by its tag. */
const ErrorBody = Schema.Struct({
  _tag: Schema.String,
  message: Schema.optional(Schema.String),
  problems: Schema.optional(Schema.Array(FlowProblem)),
});

/** Create and save answer the flow with its problems; the other writes answer the flow alone. */
const Written = Schema.Union([Schema.Struct({ flow: FlowSummary }), FlowSummary]);

const HTTP_INVALID = 400;
const HTTP_CONFLICT = 409;

const outcomeOf = (response: HttpClientResponse.HttpClientResponse) =>
  Effect.gen(function* () {
    if (response.status === 200 || response.status === 201) {
      const written = yield* Schema.decodeUnknownEffect(Written)(yield* response.json);
      return { _tag: "Done", flow: "flow" in written ? written.flow : written } as const;
    }
    const body = yield* HttpClientResponse.schemaBodyJson(ErrorBody)(response).pipe(Effect.option);
    if (response.status === HTTP_CONFLICT) {
      return Option.exists(body, ({ _tag }) => _tag === "Exists")
        ? ({ _tag: "Exists" } as const)
        : ({ _tag: "Conflict" } as const);
    }
    if (response.status === HTTP_INVALID && Option.isSome(body)) {
      const { problems, message } = body.value;
      if (problems !== undefined) return { _tag: "Problems", problems } as const;
      return { _tag: "Refused", message: message ?? "The Worker refused it." } as const;
    }
    return { _tag: "Failed", status: response.status } as const;
  });

const networkFailure = (): FlowWriteOutcome => ({ _tag: "Failed", status: 0 });

const send = (
  client: HttpClient.HttpClient,
  method: "POST" | "PUT",
  path: string,
  body: unknown,
): Effect.Effect<FlowWriteOutcome> =>
  (method === "PUT"
    ? putJson(client, path, body)
    : HttpClientRequest.post(path).pipe(
        HttpClientRequest.bodyJson(body),
        Effect.flatMap((request) => client.execute(request)),
      )
  ).pipe(Effect.flatMap(outcomeOf), Effect.orElseSucceed(networkFailure));

/** `definition` is the editor's parsed JSON; the Worker decodes and answers why it doesn't fit. */
export const createFlow = (client: HttpClient.HttpClient, title: string, definition: unknown) =>
  send(client, "POST", flowsAdminApi.flows, { title, definition });

export const saveDraft = (
  client: HttpClient.HttpClient,
  slug: string,
  input: {
    readonly title: string;
    readonly definition: unknown;
    readonly expectedRevision: number;
  },
) => send(client, "PUT", pathOf(flowsAdminApi.draft, slug), input);

export const publishFlow = (
  client: HttpClient.HttpClient,
  slug: string,
  expectedRevision: number,
) => send(client, "POST", pathOf(flowsAdminApi.publish, slug), { expectedRevision });

export const rollbackFlow = (
  client: HttpClient.HttpClient,
  slug: string,
  version: number,
  expectedRevision: number,
) => send(client, "POST", pathOf(flowsAdminApi.rollback, slug), { version, expectedRevision });

export const setLive = (
  client: HttpClient.HttpClient,
  slug: string,
  live: ReadonlyArray<LiveVariant>,
  expectedRevision: number,
) => send(client, "PUT", pathOf(flowsAdminApi.live, slug), { live, expectedRevision });

/** A version's definition, for the diff before a publish or a rollback. */
export const getVersionDefinition = (
  client: HttpClient.HttpClient,
  slug: string,
  version: number,
) =>
  getJson(
    client,
    pathOf(flowsAdminApi.version, slug).replace(":version", String(version)),
    Schema.Struct({ definition: Flow }),
  ).pipe(Effect.map(({ definition }) => definition));
