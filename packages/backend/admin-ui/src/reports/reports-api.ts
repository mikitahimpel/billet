import { Query } from "@effect/ui";
import type { ReportRow } from "@billet/backend-admin/admin-data";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

/** The most the page asks for; "On a note" counts within it. */
export const REPORTS_LIMIT = 500;

/** Never the reporter: the panel shows who was reported, the pair and what it is about. */
export const Report = Schema.Struct({
  id: Schema.String,
  reportedId: Schema.String,
  pairId: Schema.String,
  reason: Schema.String,
  details: Schema.NullOr(Schema.String),
  noteId: Schema.NullOr(Schema.String),
  createdAt: Schema.Number,
});
export type Report = typeof Report.Type;

/** `GET /admin/api/reports`: the newest reports, and how many there are in all. */
export const ReportsAnswer = Schema.Struct({ reports: Schema.Array(Report), total: Schema.Number });
export type ReportsAnswer = typeof ReportsAnswer.Type;

export type ReportsDecodes = Decodes<
  { readonly reports: ReadonlyArray<ReportRow>; readonly total: number },
  ReportsAnswer
>;

export class GetReports extends Query.Service<GetReports>()("admin/GetReports", {
  success: ReportsAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, `/admin/api/reports?limit=${REPORTS_LIMIT}`, ReportsAnswer);
    }),
  );
}
