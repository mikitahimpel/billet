import { Query } from "@effect/ui";
import { RetentionGrid } from "@billet/contracts-admin-api/analytics";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class GetRetention extends Query.Service<GetRetention>()("admin/GetRetention", {
  args: { variant: Schema.optional(Schema.String), version: Schema.optional(Schema.String) },
  success: RetentionGrid,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ variant, version }) =>
        read.analytics.retention({ query: { variant, version } }).pipe(asAdminApiError);
    }),
  );
}
