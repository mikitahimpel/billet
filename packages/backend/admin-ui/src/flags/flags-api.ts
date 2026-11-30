import { Command, Query } from "@effect/ui";
import { ExperimentKind } from "@billet/backend-flags/experiments";
import { FlagChange, FlagConfig } from "@billet/backend-flags/flag-config";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientResponse } from "effect/http";
import { AdminApiError, getJson, putJson } from "../ui/admin-http.ts";
import { PanelTag } from "../shell/me-api.ts";

/** One row of `GET /admin/api/flags`, decoded with the Schemas the Worker encodes with. */
export const FlagItem = Schema.Struct({
  key: ExperimentKey,
  kind: ExperimentKind,
  variants: Schema.Array(VariantId),
  config: FlagConfig,
  version: Schema.Int,
  updatedAt: Schema.NullOr(Schema.Number),
  updatedBy: Schema.NullOr(Schema.String),
});
export type FlagItem = typeof FlagItem.Type;

const FlagList = Schema.Struct({ items: Schema.Array(FlagItem) });
const ChangeList = Schema.Struct({ changes: Schema.Array(FlagChange) });

/** As many changes as the old panel showed on a flag's page. */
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
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, "/admin/api/flags", FlagList).pipe(Effect.map(({ items }) => items));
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
      const client = yield* HttpClient.HttpClient;
      return ({ key }) =>
        getJson(
          client,
          `/admin/api/history?key=${encodeURIComponent(key)}&limit=${HISTORY_LIMIT}`,
          ChangeList,
        ).pipe(Effect.map(({ changes }) => changes));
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

const ConflictBody = Schema.Struct({ current: Schema.Int });
const InvalidBody = Schema.Struct({ message: Schema.String });

const HTTP_CONFLICT = 409;
const HTTP_INVALID = 400;

/** `PUT /admin/api/flags/:key` against the version the form read. */
export const putFlag = (
  client: HttpClient.HttpClient,
  key: ExperimentKey,
  config: FlagConfig,
  expectedVersion: number,
): Effect.Effect<SaveOutcome> =>
  Effect.gen(function* () {
    const response = yield* putJson(client, `/admin/api/flags/${key}`, {
      config,
      expectedVersion,
    });
    if (response.status === HTTP_CONFLICT) {
      const body = yield* HttpClientResponse.schemaBodyJson(ConflictBody)(response).pipe(
        Effect.option,
      );
      return {
        _tag: "Conflict",
        current: body._tag === "Some" ? body.value.current : null,
      } as const;
    }
    if (response.status === HTTP_INVALID) {
      const body = yield* HttpClientResponse.schemaBodyJson(InvalidBody)(response).pipe(
        Effect.orElseSucceed(() => ({ message: "The server rejected this configuration." })),
      );
      return { _tag: "Refused", message: body.message } as const;
    }
    if (response.status !== 200) return { _tag: "Unavailable", status: response.status } as const;
    const item = yield* HttpClientResponse.schemaBodyJson(FlagItem)(response);
    return { _tag: "Saved", item } as const;
  }).pipe(Effect.orElseSucceed(() => ({ _tag: "Unavailable", status: 0 }) as const));
