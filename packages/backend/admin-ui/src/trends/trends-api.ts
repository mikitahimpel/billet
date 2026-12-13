import { Query } from "@effect/ui";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  Trends,
  TrendSplit,
} from "@billet/contracts-admin-api/trends";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export const TrendArgs = {
  event: Schema.String,
  metric: TrendMetric,
  interval: TrendInterval,
  range: TrendRange,
  split: TrendSplit,
  key: Schema.optional(Schema.String),
};

/** The trend's query; `key` goes only with a split by variant. */
export const trendQuery = <
  A extends { readonly split: TrendSplit; readonly key?: string | undefined },
>(
  args: A,
): Omit<A, "key"> & { readonly key: string | undefined } => ({
  ...args,
  key: args.split === "variant" ? args.key : undefined,
});

export class GetTrends extends Query.Service<GetTrends>()("admin/GetTrends", {
  args: TrendArgs,
  success: Trends,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return (args) => read.analytics.trends({ query: trendQuery(args) }).pipe(asAdminApiError);
    }),
  );
}
