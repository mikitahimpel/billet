import { Query } from "@effect/ui";
import type { AppEvents as ServerAppEvents } from "@billet/backend-admin/admin-app-events";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { DayRange } from "../routes.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

export const EventSource = Schema.Literals(["app", "server"]);
export type EventSource = typeof EventSource.Type;

export const AppEvent = Schema.Struct({
  name: Schema.String,
  label: Schema.String,
  source: EventSource,
  total: Schema.Number,
  previousTotal: Schema.Number,
  daily: Schema.Array(Schema.Number),
  pairs7d: Schema.Number,
  people: Schema.Number,
  firstDay: Schema.NullOr(Schema.String),
  lastDay: Schema.NullOr(Schema.String),
});
export type AppEvent = typeof AppEvent.Type;

export const TopDetails = Schema.Struct({
  name: Schema.String,
  items: Schema.Array(
    Schema.Struct({
      detail: Schema.String,
      count: Schema.Number,
      total: Schema.optional(Schema.Number),
    }),
  ),
});
export type TopDetails = typeof TopDetails.Type;

/** What one arm did with one hint; `actedRate` is absent under 5 shown: too few to read. */
const HintArm = Schema.Struct({
  shown: Schema.Number,
  dismissed: Schema.Number,
  acted: Schema.Number,
  actedRate: Schema.NullOr(Schema.Number),
});
export type HintArm = typeof HintArm.Type;

export const HintRate = Schema.Struct({
  hint: Schema.String,
  show: HintArm,
  hold: HintArm,
  lift: Schema.NullOr(Schema.Number),
});
export type HintRate = typeof HintRate.Type;

/** `GET /admin/api/app-events`. */
export const AppEventsAnswer = Schema.Struct({
  range: Schema.Struct({ days: Schema.Number, from: Schema.String, to: Schema.String }),
  days: Schema.Array(Schema.String),
  events: Schema.Array(AppEvent),
  top: Schema.Array(TopDetails),
  hints: Schema.Array(HintRate),
});
export type AppEventsAnswer = typeof AppEventsAnswer.Type;

export type AppEventsDecodes = Decodes<ServerAppEvents, AppEventsAnswer>;

export class GetAppEvents extends Query.Service<GetAppEvents>()("admin/GetAppEvents", {
  args: { days: DayRange },
  success: AppEventsAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ days }) => getJson(client, `/admin/api/app-events?days=${days}`, AppEventsAnswer);
    }),
  );
}
