import { Query } from "@effect/ui";
import type { RetentionGrid as ServerRetentionGrid } from "@billet/backend-admin/admin-retention";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

/** A day no pair of the week has reached, one under 5 pairs, or a share with its interval. */
export const RetentionCell = Schema.Union([
  Schema.Struct({ state: Schema.Literal("pending") }),
  Schema.Struct({ state: Schema.Literal("too-few") }),
  Schema.Struct({
    state: Schema.Literal("value"),
    count: Schema.Number,
    of: Schema.Number,
    share: Schema.Number,
    low: Schema.Number,
    high: Schema.Number,
    partial: Schema.Boolean,
  }),
]);
export type RetentionCell = typeof RetentionCell.Type;

const Cells = Schema.Array(RetentionCell);

export const RetentionRow = Schema.Struct({
  week: Schema.String,
  pairs: Schema.NullOr(Schema.Number),
  cells: Schema.Struct({ both: Cells, either: Cells, bothNote: Cells }),
});
export type RetentionRow = typeof RetentionRow.Type;

/** `GET /admin/api/retention`. */
export const RetentionAnswer = Schema.Struct({
  days: Schema.Array(Schema.Number),
  rows: Schema.Array(RetentionRow),
  options: Schema.Struct({
    variants: Schema.Array(Schema.Struct({ key: Schema.String, variant: Schema.String })),
    appVersions: Schema.Array(Schema.String),
  }),
});
export type RetentionAnswer = typeof RetentionAnswer.Type;

export type RetentionDecodes = Decodes<ServerRetentionGrid, RetentionAnswer>;

/** The filter's query string; an absent filter is left out, as the old panel did. */
export const retentionQuery = (filter: {
  readonly variant: string | undefined;
  readonly version: string | undefined;
}): string => {
  const query = new URLSearchParams();
  if (filter.variant !== undefined) query.set("variant", filter.variant);
  if (filter.version !== undefined) query.set("version", filter.version);
  return query.size === 0 ? "" : `?${query}`;
};

export class GetRetention extends Query.Service<GetRetention>()("admin/GetRetention", {
  args: { variant: Schema.optional(Schema.String), version: Schema.optional(Schema.String) },
  success: RetentionAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ variant, version }) =>
        getJson(
          client,
          `/admin/api/retention${retentionQuery({ variant, version })}`,
          RetentionAnswer,
        );
    }),
  );
}
