import { Schema } from "effect";
import { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import { LiveVariants } from "@billet/contracts-flows/live-variants";
import { FlowVersion } from "@billet/contracts-flows/web-api";
import { DayRange } from "./analytics.ts";
import { Limit } from "./share.ts";

export const FlowProblem = Schema.Struct({
  rule: Schema.String,
  /** Null for the flow as a whole. */
  step: Schema.NullOr(Schema.String),
  message: Schema.String,
});

export const FlowSummary = Schema.Struct({
  slug: FlowSlug,
  title: Schema.String,
  /** Null until the first publish. */
  live: Schema.NullOr(LiveVariants),
  revision: Schema.Number,
  /** The highest published version, 0 before the first publish. */
  latest: Schema.Number,
  hasDraft: Schema.Boolean,
  createdAt: Schema.Number,
  createdBy: Schema.String,
  updatedAt: Schema.Number,
  updatedBy: Schema.String,
}).annotate({ identifier: "FlowSummary" });

export const FlowList = Schema.Struct({ flows: Schema.Array(FlowSummary) });

const VersionMeta = {
  version: Schema.Number,
  status: Schema.Literals(["draft", "published"]),
  savedAt: Schema.Number,
  savedBy: Schema.String,
};

export const FlowDetail = Schema.Struct({
  flow: FlowSummary,
  /** The draft, or the latest version when there is none. */
  draft: Schema.Struct({
    definition: Flow,
    saved: Schema.Boolean,
    problems: Schema.Array(FlowProblem),
  }),
  versions: Schema.Array(Schema.Struct(VersionMeta)),
}).annotate({ identifier: "FlowDetail" });

export const StoredFlowVersion = Schema.Struct({ ...VersionMeta, definition: Flow }).annotate({
  identifier: "StoredFlowVersion",
});

/** A draft may have problems while it is edited; it cannot be published with any. */
export const SavedDraft = Schema.Struct({
  flow: FlowSummary,
  problems: Schema.Array(FlowProblem),
}).annotate({ identifier: "SavedDraft" });

export const FlowCounts = Schema.Struct({
  days: Schema.Number,
  steps: Schema.Array(
    Schema.Struct({
      version: Schema.Number,
      step: Schema.String,
      /** Null when too few. */
      events: Schema.Record(Schema.String, Schema.NullOr(Schema.Number)),
      options: Schema.Array(
        Schema.Struct({ option: Schema.String, count: Schema.NullOr(Schema.Number) }),
      ),
    }),
  ),
}).annotate({ identifier: "FlowCounts" });

export const FlowHistory = Schema.Struct({
  changes: Schema.Array(
    Schema.Struct({
      id: Schema.Number,
      flow: Schema.String,
      at: Schema.Number,
      by: Schema.String,
      action: Schema.Literals(["create", "save", "publish", "rollback", "variants"]),
      before: Schema.optional(Schema.Unknown),
      after: Schema.optional(Schema.Unknown),
    }),
  ),
}).annotate({ identifier: "FlowHistory" });

export const FlowParams = { slug: FlowSlug };
export const FlowVersionParams = { slug: FlowSlug, version: FlowVersion };
export const FlowCountsQuery = { days: Schema.optional(DayRange) };
export const FlowHistoryQuery = {
  slug: Schema.optional(FlowSlug),
  limit: Schema.optional(Limit(500)),
};

const Revision = Schema.Int.check(Schema.isGreaterThanOrEqualTo(1));

/** The definition is checked against `Flow` by the Worker, which says what doesn't fit. */
export const CreateFlow = Schema.Struct({ title: Schema.String, definition: Schema.Unknown });
export const SaveFlowDraft = Schema.Struct({
  title: Schema.String,
  definition: Schema.Unknown,
  expectedRevision: Revision,
});
export const PublishFlow = Schema.Struct({ expectedRevision: Revision });
export const RollbackFlow = Schema.Struct({ version: FlowVersion, expectedRevision: Revision });
export const SetLiveFlow = Schema.Struct({ live: LiveVariants, expectedRevision: Revision });

/** Publishing a draft that `validateFlow` refuses. */
export class FlowHasProblems extends Schema.TaggedError<FlowHasProblems>()(
  "FlowHasProblems",
  { message: Schema.String, problems: Schema.Array(FlowProblem) },
  { httpApiStatus: 400 },
) {}
