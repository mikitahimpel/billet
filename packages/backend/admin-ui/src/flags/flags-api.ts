import { Command, Query } from "@effect/ui";
import { FlagItem } from "@billet/contracts-admin-api/experiments";
import { FlagChange, type FlagConfig } from "@billet/contracts-domain/flag-config";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

/** As many changes as a flag's page shows. */
const HISTORY_LIMIT = 50;

export const FlagsTag = Query.Tag("flags");

export class ListFlags extends Query.Service<ListFlags>()("admin/ListFlags", {
  success: Schema.Array(FlagItem),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () =>
        read.experiments.flags().pipe(
          Effect.map(({ items }) => items),
          asAdminApiError,
        );
    }),
  );
}

export class FlagHistory extends Query.Service<FlagHistory>()("admin/FlagHistory", {
  args: { key: ExperimentKey },
  success: Schema.Array(FlagChange),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ key }) =>
        read.experiments.flagHistory({ query: { key, limit: HISTORY_LIMIT } }).pipe(
          Effect.map(({ changes }) => changes),
          asAdminApiError,
        );
    }),
  );
}

/** Refetches every query of the panel, for the top bar's reload button and "Load latest". */
export class ReloadPanel extends Command.Service<ReloadPanel>()("admin/ReloadPanel", {
  invalidates: () => [PanelTag],
}) {
  static readonly layer = this.toLayer(() => Effect.void);
}

export type SaveOutcome =
  | { readonly _tag: "Saved"; readonly item: FlagItem }
  | { readonly _tag: "Conflict"; readonly current: number | null }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Unavailable"; readonly status: number };

const saveFailure = (error: { readonly _tag: string }): SaveOutcome => {
  if (error._tag === "Conflict" && "current" in error && typeof error.current === "number") {
    return { _tag: "Conflict", current: error.current };
  }
  const refusal = refusalOf(error);
  if (refusal !== undefined) return { _tag: "Refused", message: refusal };
  return { _tag: "Unavailable", status: statusOf(error) };
};

/** `PUT /admin/api/flags/:key` against the version the form read. */
export const putFlag = (
  key: ExperimentKey,
  config: FlagConfig,
  expectedVersion: number,
): Effect.Effect<SaveOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    return yield* panel.flagWrites
      .saveFlag({ params: { key }, payload: { config, expectedVersion } })
      .pipe(
        Effect.match({
          onSuccess: (item): SaveOutcome => ({ _tag: "Saved", item }),
          onFailure: saveFailure,
        }),
      );
  });
