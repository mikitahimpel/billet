import { Query } from "@effect/ui";
import { AppStatus } from "@billet/contracts-http-api/status";
import { Effect, Option, Schema } from "effect";
import { HttpClient, HttpClientResponse } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson, putJson } from "../ui/admin-http.ts";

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

/** `GET /admin/api/status-history?limit=`, newest first; the Worker takes 1 to 200. */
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
        getJson(client, `/admin/api/status-history?limit=${limit}`, StatusChanges, {
          nullsAsAbsent: true,
        }).pipe(Effect.map(({ changes }) => changes));
    }),
  );
}

/** `dropNulls` removes the Worker's nulls, so a key it took away reads back as `null`. */
const absentAsNull = <S extends Schema.Top>(schema: S) =>
  Schema.NullOr(schema).pipe(Schema.withDecodingDefaultKey(Effect.succeed(null)));

/** The status as last saved, with who saved it. Version 0 means it was never set: then the
 * Worker sends `updatedAt` and `updatedBy` as null. */
export const StoredStatus = Schema.Struct({
  status: AppStatus,
  version: Schema.Int,
  updatedAt: absentAsNull(Schema.Number),
  updatedBy: absentAsNull(Schema.String),
});
export type StoredStatus = typeof StoredStatus.Type;

/** `GET /admin/api/status`. Answers from KV, so it works while D1 is down. */
export class GetStatus extends Query.Service<GetStatus>()("admin/GetStatus", {
  success: StoredStatus,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [StatusTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, "/admin/api/status", StoredStatus, { nullsAsAbsent: true });
    }),
  );
}

export type StatusSaveOutcome =
  | { readonly _tag: "Saved"; readonly status: AppStatus }
  | { readonly _tag: "Conflict"; readonly current: number | null }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

const ConflictBody = Schema.Struct({ current: Schema.Int });
const RefusalBody = Schema.Struct({ message: Schema.String });
const HTTP_CONFLICT = 409;
const HTTP_INVALID = 400;

/** `PUT /admin/api/status` against the version the form read. A network failure is status 0. */
export const putStatus = (
  client: HttpClient.HttpClient,
  status: AppStatus,
  expectedVersion: number,
): Effect.Effect<StatusSaveOutcome> =>
  Effect.gen(function* () {
    const response = yield* putJson(client, "/admin/api/status", { status, expectedVersion });
    if (response.status === HTTP_CONFLICT) {
      const body = yield* HttpClientResponse.schemaBodyJson(ConflictBody)(response).pipe(
        Effect.option,
      );
      return {
        _tag: "Conflict",
        current: Option.getOrNull(Option.map(body, (b) => b.current)),
      } as const;
    }
    if (response.status === HTTP_INVALID) {
      const body = yield* HttpClientResponse.schemaBodyJson(RefusalBody)(response).pipe(
        Effect.orElseSucceed(() => ({ message: "The server rejected this status." })),
      );
      return { _tag: "Refused", message: body.message } as const;
    }
    if (response.status !== 200) return { _tag: "Failed", status: response.status } as const;
    return { _tag: "Saved", status } as const;
  }).pipe(Effect.orElseSucceed((): StatusSaveOutcome => ({ _tag: "Failed", status: 0 })));
