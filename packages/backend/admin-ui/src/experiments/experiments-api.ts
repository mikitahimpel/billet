import { Query } from "@effect/ui";
import { ExperimentKind } from "@billet/backend-flags/experiments";
import { FlagConfig } from "@billet/backend-flags/flag-config";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest } from "effect/http";
import { FlagsTag } from "../flags/flags-api.ts";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";

/* `GET /admin/api/experiments`: the flag list with each experiment's results. The Worker sends a
   missing value as `null` (`respondJson`), so every optional figure is `NullOr`. */

const Interval = Schema.Struct({ low: Schema.Number, high: Schema.Number });

/** Pairs that reached day 7 (`of`), how many of them both sent a note, and its 95% interval. */
const Share = Schema.Struct({
  of: Schema.Number,
  count: Schema.Number,
  share: Schema.NullOr(Schema.Number),
  interval: Schema.NullOr(Interval),
});

const VariantReport = Schema.Struct({
  variant: Schema.String,
  pairs: Schema.Number,
  northStar: Share,
  /** Milliseconds from forming to the first note. */
  medianToFirstNote: Schema.NullOr(Schema.Number),
});
export type VariantReport = typeof VariantReport.Type;

export const VerdictKind = Schema.Literals(["no-data", "overlap", "ahead"]);
export type VerdictKind = typeof VerdictKind.Type;

const Verdict = Schema.Struct({
  kind: VerdictKind,
  leader: Schema.NullOr(Schema.String),
  small: Schema.Boolean,
  text: Schema.String,
});
export type Verdict = typeof Verdict.Type;

const Estimate = Schema.Struct({ value: Schema.Number, low: Schema.Number, high: Schema.Number });
export type Estimate = typeof Estimate.Type;

export const MetricUnit = Schema.Literals(["share", "perDay"]);
export type MetricUnit = typeof MetricUnit.Type;

export const Change = Schema.Literals(["better", "worse", "unclear"]);
export type Change = typeof Change.Type;

const VariantMetric = Schema.Struct({
  variant: Schema.String,
  pairs: Schema.Number,
  /** `null` under 5 measured pairs: the server leaves the number out ("too few"). */
  estimate: Schema.NullOr(Estimate),
  vsBaseline: Schema.NullOr(Estimate),
  change: Schema.NullOr(Change),
});
export type VariantMetric = typeof VariantMetric.Type;

const ExperimentMetric = Schema.Struct({
  id: Schema.String,
  label: Schema.String,
  description: Schema.String,
  role: Schema.Literals(["secondary", "guardrail"]),
  unit: MetricUnit,
  status: Schema.Literals(["ready", "waiting"]),
  waitingFor: Schema.NullOr(Schema.String),
  variants: Schema.Array(VariantMetric),
});
export type ExperimentMetric = typeof ExperimentMetric.Type;

const GuardrailWarning = Schema.Struct({
  metric: Schema.String,
  variant: Schema.String,
  text: Schema.String,
});

const Results = Schema.Struct({
  variants: Schema.Array(VariantReport),
  caution: Schema.String,
  verdict: Verdict,
  baseline: Schema.NullOr(Schema.String),
  metrics: Schema.Array(ExperimentMetric),
  warnings: Schema.Array(GuardrailWarning),
});
export type Results = typeof Results.Type;

export const ExperimentItem = Schema.Struct({
  key: ExperimentKey,
  kind: ExperimentKind,
  variants: Schema.Array(VariantId),
  config: FlagConfig,
  version: Schema.Int,
  updatedAt: Schema.NullOr(Schema.Number),
  updatedBy: Schema.NullOr(Schema.String),
  /** `null` until a pair has been assigned. */
  results: Schema.NullOr(Results),
});
export type ExperimentItem = typeof ExperimentItem.Type;

const ExperimentList = Schema.Struct({ items: Schema.Array(ExperimentItem) });

export class ListExperiments extends Query.Service<ListExperiments>()("admin/ListExperiments", {
  success: Schema.Array(ExperimentItem),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [FlagsTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, "/admin/api/experiments", ExperimentList).pipe(
          Effect.map(({ items }) => items),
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

const HTTP_CONFLICT = 409;

/** `POST /admin/api/experiments/:key/:action` against the version the page read; a network
 * failure is status 0. */
export const postExperimentAction = (
  client: HttpClient.HttpClient,
  key: ExperimentKey,
  action: ExperimentAction,
  expectedVersion: number,
): Effect.Effect<ActionOutcome> =>
  HttpClientRequest.post(`/admin/api/experiments/${key}/${action}`).pipe(
    HttpClientRequest.bodyJson({ expectedVersion }),
    Effect.flatMap((request) => client.execute(request)),
    Effect.map((response): ActionOutcome => {
      if (response.status === 200) return { _tag: "Done" };
      if (response.status === HTTP_CONFLICT) return { _tag: "Conflict" };
      return { _tag: "Failed", status: response.status };
    }),
    Effect.orElseSucceed((): ActionOutcome => ({ _tag: "Failed", status: 0 })),
  );
