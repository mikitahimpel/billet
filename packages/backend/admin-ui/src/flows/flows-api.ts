import { Query } from "@effect/ui";
import {
  FlowChange,
  FlowCounts,
  FlowDetail,
  FlowHasProblems,
  FlowProblem,
  FlowSummary,
} from "@billet/contracts-admin-api/flows";
import { Conflict, Exists, NotFound } from "@billet/contracts-admin-api/errors";

import { FlowSlug } from "@billet/contracts-flows/flow";
import type { LiveVariant } from "@billet/contracts-flows/live-variants";
import { Effect, Schema } from "effect";
import { DayRange } from "../routes.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

/** As many changes as a flow's page reads. */
const HISTORY_LIMIT = 200;

export const FlowsTag = Query.Tag("flows");

/** A slug from the address bar that no flow could have is a flow that isn't there. */
const slugOf = (slug: string) =>
  Schema.decodeUnknownEffect(FlowSlug)(slug).pipe(Effect.mapError(() => new NotFound()));

export class ListFlows extends Query.Service<ListFlows>()("admin/ListFlows", {
  success: Schema.Array(FlowSummary),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlowsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return () =>
        panel.flows.list().pipe(
          Effect.map(({ flows }) => flows),
          asAdminApiError,
        );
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
      const { panel } = yield* AdminClient;
      return ({ slug }) =>
        slugOf(slug).pipe(
          Effect.flatMap((flow) => panel.flows.detail({ params: { slug: flow } })),
          asAdminApiError,
        );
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
      const { panel } = yield* AdminClient;
      return ({ slug, days }) =>
        slugOf(slug).pipe(
          Effect.flatMap((flow) => panel.flows.counts({ params: { slug: flow }, query: { days } })),
          asAdminApiError,
        );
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
      const { panel } = yield* AdminClient;
      return ({ slug }) =>
        slugOf(slug).pipe(
          Effect.flatMap((flow) =>
            panel.flows.history({ query: { slug: flow, limit: HISTORY_LIMIT } }),
          ),
          Effect.map(({ changes }) => changes),
          asAdminApiError,
        );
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

const failureOf = (error: unknown): FlowWriteOutcome => {
  if (error instanceof Exists) return { _tag: "Exists" };
  if (error instanceof Conflict) return { _tag: "Conflict" };
  if (error instanceof FlowHasProblems) return { _tag: "Problems", problems: error.problems };
  const refusal = refusalOf(error);
  if (refusal !== undefined) return { _tag: "Refused", message: refusal };
  return { _tag: "Failed", status: statusOf(error) };
};

const written = <A extends FlowSummary | { readonly flow: FlowSummary }, E>(
  write: Effect.Effect<A, E, AdminClient>,
): Effect.Effect<FlowWriteOutcome, never, AdminClient> =>
  write.pipe(
    Effect.map((answer): FlowWriteOutcome => ({
      _tag: "Done",
      flow: "flow" in answer ? answer.flow : answer,
    })),
    Effect.catch((error) => Effect.succeed(failureOf(error))),
  );

/** `definition` is the editor's parsed JSON; the Worker decodes it and says why it doesn't fit. */
export const createFlow = (title: string, definition: unknown) =>
  written(
    Effect.flatMap(AdminClient, ({ panel }) =>
      panel.flows.create({ payload: { title, definition } }),
    ),
  );

export const saveDraft = (
  slug: string,
  input: {
    readonly title: string;
    readonly definition: unknown;
    readonly expectedRevision: number;
  },
) =>
  written(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return yield* panel.flows.saveDraft({
        params: { slug: yield* slugOf(slug) },
        payload: input,
      });
    }),
  );

export const publishFlow = (slug: string, expectedRevision: number) =>
  written(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return yield* panel.flows.publish({
        params: { slug: yield* slugOf(slug) },
        payload: { expectedRevision },
      });
    }),
  );

export const rollbackFlow = (slug: string, version: number, expectedRevision: number) =>
  written(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return yield* panel.flows.rollback({
        params: { slug: yield* slugOf(slug) },
        payload: { version, expectedRevision },
      });
    }),
  );

export const setLive = (slug: string, live: ReadonlyArray<LiveVariant>, expectedRevision: number) =>
  written(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return yield* panel.flows.setLive({
        params: { slug: yield* slugOf(slug) },
        payload: { live, expectedRevision },
      });
    }),
  );
