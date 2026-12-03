import { Query } from "@effect/ui";
import type { Overview as ServerOverview } from "@billet/backend-admin/admin-overview";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { DayRange } from "../routes.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

const Interval = Schema.Struct({ low: Schema.Number, high: Schema.Number });

/** A share with how many it rests on; `share` and `interval` are absent while `of` is 0. */
export const Share = Schema.Struct({
  of: Schema.Number,
  count: Schema.Number,
  share: Schema.optional(Schema.Number),
  interval: Schema.optional(Interval),
});
export type Share = typeof Share.Type;

export const Stat = Schema.Struct({
  current: Schema.NullOr(Schema.Number),
  previous: Schema.NullOr(Schema.Number),
  series: Schema.Array(Schema.NullOr(Schema.Number)),
});
export type Stat = typeof Stat.Type;

export const ShareStat = Schema.Struct({ current: Share, previous: Share });
export type ShareStat = typeof ShareStat.Type;

export const OverviewFunnelStep = Schema.Struct({
  step: Schema.String,
  label: Schema.String,
  count: Schema.NullOr(Schema.Number),
  note: Schema.optional(Schema.String),
});
export type OverviewFunnelStep = typeof OverviewFunnelStep.Type;

/** `GET /admin/api/overview`, as much of it as the page shows. */
export const OverviewAnswer = Schema.Struct({
  range: Schema.Struct({ days: Schema.Number, from: Schema.String, to: Schema.String }),
  stats: Schema.Struct({
    installs: Stat,
    dau: Stat,
    wau: Stat,
    newPairs: Stat,
    notesPerPairPerDay: Stat,
    pairCompletion: ShareStat,
    d1: ShareStat,
    d7: ShareStat,
  }),
  totals: Schema.Struct({ users: Schema.Number }),
  daily: Schema.Array(
    Schema.Struct({
      day: Schema.String,
      dau: Schema.Number,
      wau: Schema.Number,
      notes: Schema.Number,
    }),
  ),
  funnel: Schema.Array(OverviewFunnelStep),
});
export type OverviewAnswer = typeof OverviewAnswer.Type;

export type OverviewDecodes = Decodes<ServerOverview, OverviewAnswer>;

export class GetOverview extends Query.Service<GetOverview>()("admin/GetOverview", {
  args: { days: DayRange },
  success: OverviewAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ days }) => getJson(client, `/admin/api/overview?days=${days}`, OverviewAnswer);
    }),
  );
}
