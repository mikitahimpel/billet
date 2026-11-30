import { Query } from "@effect/ui";
import type { Trends as ServerTrends } from "@billet/backend-admin/admin-trends";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  TrendSplit,
} from "@billet/backend-admin/admin-trends";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

export const TrendPoint = Schema.Struct({
  start: Schema.String,
  value: Schema.NullOr(Schema.Number),
  previous: Schema.NullOr(Schema.Number),
  source: Schema.Literals(["d1", "analytics-engine"]),
});
export type TrendPoint = typeof TrendPoint.Type;

export const TrendGroup = Schema.Struct({
  group: Schema.String,
  total: Schema.NullOr(Schema.Number),
  previousTotal: Schema.NullOr(Schema.Number),
  points: Schema.Array(TrendPoint),
});
export type TrendGroup = typeof TrendGroup.Type;

export const TrendEngine = Schema.Literals(["used", "not-applicable", "unavailable"]);
export type TrendEngine = typeof TrendEngine.Type;

/** `GET /admin/api/trends`. The Worker writes an absent `key` as null. */
export const TrendsAnswer = Schema.Struct({
  today: Schema.String,
  query: Schema.Struct({
    event: Schema.String,
    metric: TrendMetric,
    interval: TrendInterval,
    range: TrendRange,
    split: TrendSplit,
    key: Schema.optional(Schema.NullOr(Schema.String)),
  }),
  from: Schema.String,
  previousFrom: Schema.String,
  engine: TrendEngine,
  groups: Schema.Array(TrendGroup),
  experiments: Schema.Array(Schema.String),
});
export type TrendsAnswer = typeof TrendsAnswer.Type;

export type TrendsDecodes = Decodes<ServerTrends, TrendsAnswer>;

export const TrendArgs = {
  event: Schema.String,
  metric: TrendMetric,
  interval: TrendInterval,
  range: TrendRange,
  split: TrendSplit,
  key: Schema.optional(Schema.String),
};

/** The trend's query string; `key` goes only with a split by variant, as the old panel sent it. */
export const trendQuery = (args: {
  readonly event: string;
  readonly metric: string;
  readonly interval: string;
  readonly range: string;
  readonly split: string;
  readonly key?: string | undefined;
}): string => {
  const query = new URLSearchParams({
    event: args.event,
    metric: args.metric,
    interval: args.interval,
    range: args.range,
    split: args.split,
  });
  if (args.split === "variant" && args.key !== undefined) query.set("key", args.key);
  return query.toString();
};

export class GetTrends extends Query.Service<GetTrends>()("admin/GetTrends", {
  args: TrendArgs,
  success: TrendsAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return (args) => getJson(client, `/admin/api/trends?${trendQuery(args)}`, TrendsAnswer);
    }),
  );
}
