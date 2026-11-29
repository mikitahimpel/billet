import { Query } from "@effect/ui";
import { AppStatus } from "@billet/contracts-http-api/status";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";

/** One saved status: the whole status as it was set, by whom and when. */
export const StatusChange = Schema.Struct({
  version: Schema.Int,
  at: Schema.Number,
  by: Schema.String,
  status: AppStatus,
});
export type StatusChange = typeof StatusChange.Type;

const StatusChanges = Schema.Struct({ changes: Schema.Array(StatusChange) });

export const StatusTag = Query.Tag("status");

/** `GET /admin/api/status/history?limit=`, newest first; the Worker takes 1 to 200. */
export class StatusHistory extends Query.Service<StatusHistory>()("admin/StatusHistory", {
  args: { limit: Schema.Int },
  success: Schema.Array(StatusChange),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [StatusTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ limit }) =>
        getJson(client, `/admin/api/status/history?limit=${limit}`, StatusChanges, {
          nullsAsAbsent: true,
        }).pipe(Effect.map(({ changes }) => changes));
    }),
  );
}
