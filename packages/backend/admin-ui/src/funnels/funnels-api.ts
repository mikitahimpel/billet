import { Query } from "@effect/ui";
import { type FunnelResult as ServerFunnelResult } from "@billet/backend-admin/admin-funnel";
import type { SavedFunnel as ServerSavedFunnel } from "@billet/backend-admin/funnel-store";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";
import { FunnelDefinition } from "@billet/contracts-admin-api/funnel";

export const FunnelStepResult = Schema.Struct({
  name: Schema.String,
  count: Schema.NullOr(Schema.Number),
  fromPrevious: Schema.NullOr(
    Schema.Struct({ share: Schema.Number, low: Schema.Number, high: Schema.Number }),
  ),
  fromFirst: Schema.NullOr(Schema.Number),
  medianFromPrevious: Schema.NullOr(Schema.Number),
});
export type FunnelStepResult = typeof FunnelStepResult.Type;

export const FunnelGroup = Schema.Struct({
  variant: Schema.NullOr(Schema.String),
  entered: Schema.NullOr(Schema.Number),
  steps: Schema.Array(FunnelStepResult),
});
export type FunnelGroup = typeof FunnelGroup.Type;

/** `GET /admin/api/funnel`. */
export const FunnelAnswer = Schema.Struct({
  groups: Schema.Array(FunnelGroup),
  experiments: Schema.Array(Schema.String),
});
export type FunnelAnswer = typeof FunnelAnswer.Type;

export type FunnelDecodes = Decodes<ServerFunnelResult, FunnelAnswer>;

export const SavedFunnel = Schema.Struct({
  id: Schema.String,
  name: Schema.String,
  definition: FunnelDefinition,
  createdBy: Schema.String,
});
export type SavedFunnel = typeof SavedFunnel.Type;

export type SavedFunnelDecodes = Decodes<ServerSavedFunnel, SavedFunnel>;

/** `GET /admin/api/funnels`: the saved funnels and the closed list of names a step may be. */
export const SavedFunnelsAnswer = Schema.Struct({
  funnels: Schema.Array(SavedFunnel),
  events: Schema.Array(Schema.String),
});
export type SavedFunnelsAnswer = typeof SavedFunnelsAnswer.Type;

export const FunnelsTag = Query.Tag("funnels");

export const FunnelArgs = {
  steps: Schema.Array(Schema.String),
  window: Schema.String,
  unit: Schema.String,
  range: Schema.String,
  split: Schema.optional(Schema.String),
};

/** The funnel's query string. */
export const funnelQuery = (args: {
  readonly steps: ReadonlyArray<string>;
  readonly window: string;
  readonly unit: string;
  readonly range: string;
  readonly split?: string | undefined;
}): string => {
  const query = new URLSearchParams({
    steps: args.steps.join(","),
    window: args.window,
    unit: args.unit,
    range: args.range,
  });
  if (args.split !== undefined) query.set("split", args.split);
  return query.toString();
};

export class GetFunnel extends Query.Service<GetFunnel>()("admin/GetFunnel", {
  args: FunnelArgs,
  success: FunnelAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return (args) => getJson(client, `/admin/api/funnel?${funnelQuery(args)}`, FunnelAnswer);
    }),
  );
}

export class ListSavedFunnels extends Query.Service<ListSavedFunnels>()("admin/ListSavedFunnels", {
  success: SavedFunnelsAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FunnelsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, "/admin/api/funnels", SavedFunnelsAnswer);
    }),
  );
}

export const WriteOutcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Failed", { message: Schema.String }),
]);
export type WriteOutcome = typeof WriteOutcome.Type;

const InvalidBody = Schema.Struct({ message: Schema.String });

const UNREACHABLE = "Can't reach the server. Check your connection and try again.";

/** What a refused write says: the server's reason for a 400, else a fixed line per status. */
const failureOf = (response: HttpClientResponse.HttpClientResponse) =>
  Effect.gen(function* () {
    if (response.status === 400) {
      const body = yield* HttpClientResponse.schemaBodyJson(InvalidBody)(response).pipe(
        Effect.option,
      );
      if (body._tag === "Some") return body.value.message;
    }
    if (response.status === 403) return "Not authorised through Cloudflare Access.";
    if (response.status === 404) return "Not found: it may already be gone.";
    return "The Worker did not answer. Nothing changed; try again.";
  });

const outcomeOf =
  (expected: number) =>
  (response: HttpClientResponse.HttpClientResponse): Effect.Effect<WriteOutcome> =>
    response.status === expected
      ? Effect.succeed({ _tag: "Done" })
      : failureOf(response).pipe(
          Effect.map((message): WriteOutcome => ({ _tag: "Failed", message })),
          Effect.orElseSucceed((): WriteOutcome => ({ _tag: "Failed", message: UNREACHABLE })),
        );

/** `POST /admin/api/funnels`: a name and the steps, window and unit; never a count. */
export const postFunnel = (
  client: HttpClient.HttpClient,
  name: string,
  definition: FunnelDefinition,
): Effect.Effect<WriteOutcome> =>
  HttpClientRequest.post("/admin/api/funnels").pipe(
    HttpClientRequest.bodyJson({ name, definition }),
    Effect.flatMap((request) => client.execute(request)),
    Effect.flatMap(outcomeOf(201)),
    Effect.orElseSucceed((): WriteOutcome => ({ _tag: "Failed", message: UNREACHABLE })),
  );

/** `DELETE /admin/api/funnels/<id>`: only the saved definition goes. */
export const deleteFunnel = (
  client: HttpClient.HttpClient,
  id: string,
): Effect.Effect<WriteOutcome> =>
  client.execute(HttpClientRequest.delete(`/admin/api/funnels/${encodeURIComponent(id)}`)).pipe(
    Effect.flatMap(outcomeOf(204)),
    Effect.orElseSucceed((): WriteOutcome => ({ _tag: "Failed", message: UNREACHABLE })),
  );
