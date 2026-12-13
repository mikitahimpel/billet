import { Query } from "@effect/ui";
import {
  FunnelDefinition,
  FunnelRange,
  FunnelResult,
  FunnelUnit,
  FunnelWindow,
  SavedFunnels,
} from "@billet/contracts-admin-api/funnel";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

export const FunnelsTag = Query.Tag("funnels");

export const FunnelArgs = {
  steps: Schema.Array(Schema.String),
  window: FunnelWindow,
  unit: FunnelUnit,
  range: FunnelRange,
  split: Schema.optional(Schema.String),
};

export class GetFunnel extends Query.Service<GetFunnel>()("admin/GetFunnel", {
  args: FunnelArgs,
  success: FunnelResult,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return (query) => read.analytics.funnel({ query }).pipe(asAdminApiError);
    }),
  );
}

export class ListSavedFunnels extends Query.Service<ListSavedFunnels>()("admin/ListSavedFunnels", {
  success: SavedFunnels,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FunnelsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () => read.analytics.funnels().pipe(asAdminApiError);
    }),
  );
}

export const WriteOutcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Failed", { message: Schema.String }),
]);
export type WriteOutcome = typeof WriteOutcome.Type;

const UNREACHABLE = "Can't reach the server. Check your connection and try again.";

/** What a refused write says: the Worker's reason when it gave one, else a line per status. */
const failureText = (error: unknown): string => {
  const refusal = refusalOf(error);
  if (refusal !== undefined) return refusal;
  switch (statusOf(error)) {
    case 0:
      return UNREACHABLE;
    case 403:
      return "Not authorised through Cloudflare Access.";
    case 404:
      return "Not found: it may already be gone.";
    default:
      return "The Worker did not answer. Nothing changed; try again.";
  }
};

const asOutcome = <A, E, R>(
  effect: Effect.Effect<A, E, R>,
): Effect.Effect<WriteOutcome, never, R> =>
  effect.pipe(
    Effect.as<WriteOutcome>({ _tag: "Done" }),
    Effect.catch((error) =>
      Effect.succeed<WriteOutcome>({ _tag: "Failed", message: failureText(error) }),
    ),
  );

/** A name and the steps, window and unit; never a count. */
export const postFunnel = (name: string, definition: FunnelDefinition) =>
  Effect.flatMap(AdminClient, ({ panel }) =>
    asOutcome(panel.funnelWrites.saveFunnel({ payload: { name, definition } })),
  );

/** Only the saved definition goes. */
export const deleteFunnel = (id: string) =>
  Effect.flatMap(AdminClient, ({ panel }) =>
    asOutcome(panel.funnelWrites.deleteFunnel({ params: { id } })),
  );
