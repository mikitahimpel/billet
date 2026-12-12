import { Query } from "@effect/ui";
import { OnboardingStats } from "@billet/contracts-admin-api/operations";
import { Effect } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class GetOnboarding extends Query.Service<GetOnboarding>()("admin/GetOnboarding", {
  success: OnboardingStats,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () => read.operations.onboarding().pipe(asAdminApiError);
    }),
  );
}
