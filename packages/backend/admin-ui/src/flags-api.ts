import { Query } from "@effect/ui";
import { FlagConfig } from "@billet/backend-flags/flag-config";
import { ExperimentKind } from "@billet/backend-flags/experiments";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";

/** One row of `GET /admin/api/flags`, decoded with the same Schemas the Worker encodes with. */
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

export class FlagsLoadError extends Schema.TaggedError<FlagsLoadError>()("FlagsLoadError", {
  status: Schema.Number,
}) {}

export const FlagsTag = Query.Tag("flags");

export class ListFlags extends Query.Service<ListFlags>()("admin/ListFlags", {
  success: Schema.Array(FlagItem),
  error: FlagsLoadError,
  staleTime: "30 seconds",
  tags: [FlagsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () =>
        Effect.gen(function* () {
          const response = yield* client.get("/admin/api/flags");
          if (response.status !== 200)
            return yield* new FlagsLoadError({ status: response.status });
          const { items } = yield* HttpClientResponse.schemaBodyJson(FlagList)(response);
          return items;
        }).pipe(
          Effect.catchTags({
            HttpClientError: () => Effect.fail(new FlagsLoadError({ status: 0 })),
            SchemaError: () => Effect.fail(new FlagsLoadError({ status: 200 })),
          }),
        );
    }),
  );
}

export type SaveOutcome =
  | { readonly _tag: "Saved"; readonly item: FlagItem }
  | { readonly _tag: "Conflict" }
  | { readonly _tag: "Refused"; readonly message: string };

const ErrorBody = Schema.Struct({ message: Schema.String });

/** `PUT /admin/api/flags/:key` against the version the form read; another save in between is 409. */
export const putFlag = (
  client: HttpClient.HttpClient,
  key: ExperimentKey,
  config: FlagConfig,
  expectedVersion: number,
) =>
  Effect.gen(function* () {
    const request = yield* HttpClientRequest.put(`/admin/api/flags/${key}`).pipe(
      HttpClientRequest.bodyJson({ config, expectedVersion }),
    );
    const response = yield* client.execute(request);
    if (response.status === 409) return { _tag: "Conflict" } as const;
    if (response.status >= 400) {
      const body = yield* HttpClientResponse.schemaBodyJson(ErrorBody)(response).pipe(
        Effect.orElseSucceed(() => ({ message: `HTTP ${response.status}` })),
      );
      return { _tag: "Refused", message: body.message } as const;
    }
    const item = yield* HttpClientResponse.schemaBodyJson(FlagItem)(response);
    return { _tag: "Saved", item } as const;
  });
