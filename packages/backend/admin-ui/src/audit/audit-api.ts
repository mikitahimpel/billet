import { Query } from "@effect/ui";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import { FlagChange } from "@billet/contracts-domain/flag-config";

const ChangeList = Schema.Struct({ changes: Schema.Array(FlagChange) });

/** The most the Worker sends of the flag history at once. */
export const FLAG_CHANGES_LIMIT = 500;
/** The most the Worker sends of the status history at once. */
export const STATUS_CHANGES_LIMIT = 200;

/** Every flag change and pair override, newest first, across all flags. */
export class ListAudit extends Query.Service<ListAudit>()("admin/ListAudit", {
  success: Schema.Array(FlagChange),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, `/admin/api/flag-history?limit=${FLAG_CHANGES_LIMIT}`, ChangeList).pipe(
          Effect.map(({ changes }) => changes),
        );
    }),
  );
}
