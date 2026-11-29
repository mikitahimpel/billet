import { Query } from "@effect/ui";
import type { FeatureUsage as ServerFeatureUsage } from "@billet/backend-admin/admin-features";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

/** Pairs that used it, of the active ones; null when either is under 5: "too few". */
export const UsageShare = Schema.NullOr(
  Schema.Struct({
    count: Schema.Number,
    of: Schema.Number,
    share: Schema.Number,
    low: Schema.Number,
    high: Schema.Number,
  }),
);
export type UsageShare = typeof UsageShare.Type;

export const FeatureRow = Schema.Struct({
  area: Schema.String,
  event: Schema.NullOr(Schema.String),
  cells: Schema.Array(Schema.Struct({ d7: UsageShare, d30: UsageShare })),
});
export type FeatureRow = typeof FeatureRow.Type;

export const FeatureGroup = Schema.Struct({
  variant: Schema.NullOr(Schema.String),
  active: Schema.Struct({ d7: Schema.NullOr(Schema.Number), d30: Schema.NullOr(Schema.Number) }),
});
export type FeatureGroup = typeof FeatureGroup.Type;

/** `GET /admin/api/features`. */
export const FeaturesAnswer = Schema.Struct({
  from: Schema.Struct({ d7: Schema.String, d30: Schema.String }),
  groups: Schema.Array(FeatureGroup),
  areas: Schema.Array(Schema.Struct({ area: Schema.String, label: Schema.String })),
  rows: Schema.Array(FeatureRow),
  experiments: Schema.Array(Schema.String),
});
export type FeaturesAnswer = typeof FeaturesAnswer.Type;

export type FeaturesDecodes = Decodes<ServerFeatureUsage, FeaturesAnswer>;

export class GetFeatures extends Query.Service<GetFeatures>()("admin/GetFeatures", {
  args: { split: Schema.optional(Schema.String) },
  success: FeaturesAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ split }) =>
        getJson(
          client,
          `/admin/api/features${split === undefined ? "" : `?split=${encodeURIComponent(split)}`}`,
          FeaturesAnswer,
        );
    }),
  );
}
