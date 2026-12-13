import { Query } from "@effect/ui";
import { FeatureUsage } from "@billet/contracts-admin-api/analytics";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class GetFeatures extends Query.Service<GetFeatures>()("admin/GetFeatures", {
  args: { split: Schema.optional(Schema.String) },
  success: FeatureUsage,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ split }) => read.analytics.features({ query: { split } }).pipe(asAdminApiError);
    }),
  );
}
