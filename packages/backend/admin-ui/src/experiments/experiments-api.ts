import { Query } from "@effect/ui";
import { ExperimentItem } from "@billet/contracts-admin-api/experiments";
import type { ExperimentKey } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, statusOf } from "../ui/admin-client.ts";

export class ListExperiments extends Query.Service<ListExperiments>()("admin/ListExperiments", {
  success: Schema.Array(ExperimentItem),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () =>
        read.experiments.experiments().pipe(
          Effect.map(({ items }) => items),
          asAdminApiError,
        );
    }),
  );
}

export const ExperimentAction = Schema.Literals(["start", "stop", "kill", "unkill"]);
export type ExperimentAction = typeof ExperimentAction.Type;

export type ActionOutcome =
  | { readonly _tag: "Done" }
  | { readonly _tag: "Conflict" }
  | { readonly _tag: "Failed"; readonly status: number };

/** `POST /admin/api/experiments/:key/:action` against the version the page read; a network
 * failure is status 0. */
export const postExperimentAction = (
  key: ExperimentKey,
  action: ExperimentAction,
  expectedVersion: number,
): Effect.Effect<ActionOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    return yield* panel.flagWrites
      .experimentAction({ params: { key, action }, payload: { expectedVersion } })
      .pipe(
        Effect.match({
          onSuccess: (): ActionOutcome => ({ _tag: "Done" }),
          onFailure: (error): ActionOutcome =>
            error._tag === "Conflict"
              ? { _tag: "Conflict" }
              : { _tag: "Failed", status: statusOf(error) },
        }),
      );
  });
