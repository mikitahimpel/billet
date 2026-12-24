import { Query } from "@effect/ui";
import { StatusChange, StoredAppStatus } from "@billet/contracts-admin-api/operations";
import type { AppStatus } from "@billet/contracts-http-api/status";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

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
      const { read } = yield* AdminClient;
      return ({ limit }) =>
        read.operations.statusHistory({ query: { limit } }).pipe(
          Effect.map(({ changes }) => changes),
          asAdminApiError,
        );
    }),
  );
}

/** `GET /admin/api/status`. Answers from KV, so it works while D1 is down. */
export class GetStatus extends Query.Service<GetStatus>()("admin/GetStatus", {
  success: StoredAppStatus,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [StatusTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () => read.operations.status().pipe(asAdminApiError);
    }),
  );
}

export type StatusSaveOutcome =
  | { readonly _tag: "Saved"; readonly status: AppStatus }
  | { readonly _tag: "Conflict"; readonly current: number | null }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

const saveFailure = (error: { readonly _tag: string }): StatusSaveOutcome => {
  if (error._tag === "Conflict" && "current" in error && typeof error.current === "number") {
    return { _tag: "Conflict", current: error.current };
  }
  const refusal = refusalOf(error);
  if (refusal !== undefined) return { _tag: "Refused", message: refusal };
  return { _tag: "Failed", status: statusOf(error) };
};

/** `PUT /admin/api/status` against the version the form read. A network failure is status 0. */
export const putStatus = (
  status: AppStatus,
  expectedVersion: number,
): Effect.Effect<StatusSaveOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    return yield* panel.statusWrites.saveStatus({ payload: { status, expectedVersion } }).pipe(
      Effect.match({
        onSuccess: (): StatusSaveOutcome => ({ _tag: "Saved", status }),
        onFailure: saveFailure,
      }),
    );
  });
