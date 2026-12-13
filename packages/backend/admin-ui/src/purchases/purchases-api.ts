import { Query } from "@effect/ui";
import { Purchases } from "@billet/contracts-admin-api/operations";
import { Effect } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

/** The most the page asks for of each list; the stat tiles say "newest 500". */
export const PURCHASES_LIMIT = 500;

export class GetPurchases extends Query.Service<GetPurchases>()("admin/GetPurchases", {
  success: Purchases,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () =>
        read.operations.purchases({ query: { limit: PURCHASES_LIMIT } }).pipe(asAdminApiError);
    }),
  );
}
