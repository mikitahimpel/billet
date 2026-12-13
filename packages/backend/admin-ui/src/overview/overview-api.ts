import { Query } from "@effect/ui";
import { Overview } from "@billet/contracts-admin-api/analytics";
import { Effect } from "effect";
import { DayRange } from "../routes.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class GetOverview extends Query.Service<GetOverview>()("admin/GetOverview", {
  args: { days: DayRange },
  success: Overview,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ days }) => read.analytics.overview({ query: { days } }).pipe(asAdminApiError);
    }),
  );
}
