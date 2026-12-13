import { Query } from "@effect/ui";
import { PairDetail } from "@billet/contracts-admin-api/pairs";
import type { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Effect, Schema } from "effect";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

/** A pair, or none with that id; any other answer fails the query. */
export const PairLookup = Schema.Union([
  Schema.TaggedStruct("Found", { pair: PairDetail }),
  Schema.TaggedStruct("Missing", {}),
]);
export type PairLookup = typeof PairLookup.Type;

const HTTP_NOT_FOUND = 404;

/** `GET /admin/api/pairs/:pairId`: one pair by id, never by person. */
export class GetPair extends Query.Service<GetPair>()("admin/GetPair", {
  args: { pairId: PairId },
  success: PairLookup,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ pairId }) =>
        read.pairs.pair({ params: { pairId } }).pipe(
          Effect.map((pair): PairLookup => ({ _tag: "Found", pair })),
          asAdminApiError,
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

const overrideOutcome = (error: { readonly _tag: string }): OverrideOutcome => {
  const refusal = refusalOf(error);
  return refusal === undefined
    ? { _tag: "Failed", status: statusOf(error) }
    : { _tag: "Refused", message: refusal };
};

/** Sets a variant for one pair and flag, or clears it with `variant` null. A network failure is
 * status 0. */
export const sendOverride = (
  pairId: PairId,
  key: ExperimentKey,
  variant: VariantId | null,
): Effect.Effect<OverrideOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    const params = { pairId, key };
    const request =
      variant === null
        ? panel.flagWrites.clearOverride({ params })
        : panel.flagWrites.setOverride({ params, payload: { variant } });
    return yield* request.pipe(
      Effect.match({
        onSuccess: (): OverrideOutcome => ({ _tag: "Done" }),
        onFailure: overrideOutcome,
      }),
    );
  });
