import { Query } from "@effect/ui";
import { AppEvents } from "@billet/contracts-admin-api/panel";
import { Effect } from "effect";
import { DayRange } from "../routes.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class GetAppEvents extends Query.Service<GetAppEvents>()("admin/GetAppEvents", {
  args: { days: DayRange },
  success: AppEvents,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return ({ days }) => panel.insights.appEvents({ query: { days } }).pipe(asAdminApiError);
    }),
  );
}
