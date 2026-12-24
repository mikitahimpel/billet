import { Query } from "@effect/ui";
import { FlagChange } from "@billet/contracts-domain/flag-config";
import { Effect, Schema } from "effect";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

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
      const { read } = yield* AdminClient;
      return () =>
        read.experiments.flagHistory({ query: { limit: FLAG_CHANGES_LIMIT } }).pipe(
          Effect.map(({ changes }) => changes),
          asAdminApiError,
        );
    }),
  );
}
