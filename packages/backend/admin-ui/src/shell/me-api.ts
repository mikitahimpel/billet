import { Query } from "@effect/ui";
import { Me } from "@billet/contracts-admin-api/panel";
import { Effect } from "effect";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export const PanelTag = Query.Tag("panel");

export class GetMe extends Query.Service<GetMe>()("admin/GetMe", {
  success: Me,
  error: AdminApiError,
  staleTime: "Infinity",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return () => panel.session.me().pipe(asAdminApiError);
    }),
  );
}
