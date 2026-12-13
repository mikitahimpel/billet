import { Query } from "@effect/ui";
import { Reports } from "@billet/contracts-admin-api/panel";
import { Effect } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

/** The most the page asks for; "On a note" counts within it. */
export const REPORTS_LIMIT = 500;

export class GetReports extends Query.Service<GetReports>()("admin/GetReports", {
  success: Reports,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return () =>
        panel.insights.reports({ query: { limit: REPORTS_LIMIT } }).pipe(asAdminApiError);
    }),
  );
}
