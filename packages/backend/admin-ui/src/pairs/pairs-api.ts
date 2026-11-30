import { Query } from "@effect/ui";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";

/** `GET /admin/api/pairs/:pairId`: one pair by id, never by person. */
export const Pair = Schema.Struct({
  pairId: PairId,
  /** The pair's id as Analytics Engine stores it. */
  pairHash: Schema.String,
  members: Schema.Number,
  pairedAt: Schema.NullOr(Schema.Number),
  assignments: Schema.Array(
    Schema.Struct({ key: Schema.String, variant: Schema.String, assignedAt: Schema.Number }),
  ),
  overrides: Schema.Array(
    Schema.Struct({
      key: Schema.String,
      variant: Schema.String,
      setAt: Schema.Number,
      setBy: Schema.String,
    }),
  ),
  /** What the pair is sent now and why; `variant` is `null` when the flag is not listed for it. */
  decisions: Schema.Array(
    Schema.Struct({
      key: Schema.String,
      variant: Schema.NullOr(Schema.String),
      reason: Schema.String,
    }),
  ),
  events: Schema.Array(Schema.Struct({ name: Schema.String, count: Schema.Number })),
});
export type Pair = typeof Pair.Type;

/** A pair, or none with that id; any other answer fails the query. */
export const PairLookup = Schema.Union([
  Schema.TaggedStruct("Found", { pair: Pair }),
  Schema.TaggedStruct("Missing", {}),
]);
export type PairLookup = typeof PairLookup.Type;

const HTTP_NOT_FOUND = 404;

export class GetPair extends Query.Service<GetPair>()("admin/GetPair", {
  args: { pairId: PairId },
  success: PairLookup,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ pairId }) =>
        getJson(client, `/admin/api/pairs/${encodeURIComponent(pairId)}`, Pair).pipe(
          Effect.map((pair): PairLookup => ({ _tag: "Found", pair })),
          Effect.catchIf(
            (error) => error.status === HTTP_NOT_FOUND,
            () => Effect.succeed<PairLookup>({ _tag: "Missing" }),
          ),
        );
    }),
  );
}

export type OverrideOutcome =
  | { readonly _tag: "Done" }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

const Refusal = Schema.Struct({ message: Schema.String });
const HTTP_INVALID = 400;

const outcomeOf = (response: HttpClientResponse.HttpClientResponse) =>
  Effect.gen(function* () {
    if (response.status === 204 || response.status === 200) return { _tag: "Done" } as const;
    if (response.status === HTTP_INVALID) {
      const body = yield* HttpClientResponse.schemaBodyJson(Refusal)(response).pipe(
        Effect.orElseSucceed(() => ({ message: "The server rejected this override." })),
      );
      return { _tag: "Refused", message: body.message } as const;
    }
    return { _tag: "Failed", status: response.status } as const;
  });

const overridePath = (pairId: PairId, key: ExperimentKey) =>
  `/admin/api/pairs/${encodeURIComponent(pairId)}/overrides/${key}`;

/** `PUT` a variant for one pair and flag, or `DELETE` it with `variant` null. A network failure
 * is status 0. */
export const sendOverride = (
  client: HttpClient.HttpClient,
  pairId: PairId,
  key: ExperimentKey,
  variant: VariantId | null,
): Effect.Effect<OverrideOutcome> => {
  const request =
    variant === null
      ? Effect.succeed(HttpClientRequest.delete(overridePath(pairId, key)))
      : HttpClientRequest.put(overridePath(pairId, key)).pipe(
          HttpClientRequest.bodyJson({ variant }),
        );
  return request.pipe(
    Effect.flatMap((built) => client.execute(built)),
    Effect.flatMap(outcomeOf),
    Effect.orElseSucceed((): OverrideOutcome => ({ _tag: "Failed", status: 0 })),
  );
};
