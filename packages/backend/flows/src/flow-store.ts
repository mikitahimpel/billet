import { Context, type Effect, type Option, Schema } from "effect";
import type { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import { FlowVersion } from "@billet/contracts-flows/web-api";
import type { FlowConflict, FlowExists, FlowNotFound, FlowsUnavailable } from "./flows-error.ts";

const WEIGHT_MAX = 100;
const VARIANTS_MAX = 4;

/** One published version a visitor may be given, with its whole-number share. */
export const LiveVariant = Schema.Struct({
  version: FlowVersion,
  weight: Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: WEIGHT_MAX })),
});
export type LiveVariant = typeof LiveVariant.Type;

/** One version alone, or an A/B test of a few, each version once. */
export const LiveVariants = Schema.Array(LiveVariant).check(
  Schema.isMinLength(1),
  Schema.isMaxLength(VARIANTS_MAX),
  Schema.makeFilter(
    (variants) =>
      new Set(variants.map(({ version }) => version)).size === variants.length ||
      "each version may be live once",
  ),
);

export interface FlowSummary {
  readonly slug: FlowSlug;
  readonly title: string;
  /** Null until the first publish. */
  readonly live: ReadonlyArray<LiveVariant> | null;
  /** Goes up by one per change, so two editors cannot overwrite each other. */
  readonly revision: number;
  /** The highest published version, 0 before the first publish. */
  readonly latest: number;
  readonly hasDraft: boolean;
  readonly createdAt: number;
  readonly createdBy: string;
  readonly updatedAt: number;
  readonly updatedBy: string;
}

export type VersionStatus = "draft" | "published";

export interface StoredVersion {
  readonly version: number;
  readonly status: VersionStatus;
  readonly definition: Flow;
  readonly savedAt: number;
  readonly savedBy: string;
}

export type FlowChangeAction = "create" | "save" | "publish" | "rollback" | "variants";

/** One line of the audit log, as `flag_changes`: who, when, what, before and after. */
export interface FlowChange {
  readonly id: number;
  readonly flow: string;
  readonly at: number;
  readonly by: string;
  readonly action: FlowChangeAction;
  readonly before: unknown;
  readonly after: unknown;
}

interface Edit {
  readonly slug: FlowSlug;
  readonly expectedRevision: number;
  readonly by: string;
  readonly at: number;
}

/**
 * Flows and their versions. A published version is never edited and nothing is deleted. A flow
 * has at most one draft, numbered one past the latest published version. Each change writes its
 * `flow_changes` line in the same batch. Checking a draft with `validateFlow` is the caller's
 * job (`flow-editor.ts`). `test/flow-store-contract.ts` is what any implementation must pass.
 */
export class FlowStore extends Context.Service<
  FlowStore,
  {
    readonly list: Effect.Effect<ReadonlyArray<FlowSummary>, FlowsUnavailable>;
    readonly find: (slug: FlowSlug) => Effect.Effect<Option.Option<FlowSummary>, FlowsUnavailable>;
    /** Every version, newest first. */
    readonly versions: (
      slug: FlowSlug,
    ) => Effect.Effect<ReadonlyArray<Omit<StoredVersion, "definition">>, FlowsUnavailable>;
    readonly version: (
      slug: FlowSlug,
      version: number,
    ) => Effect.Effect<Option.Option<StoredVersion>, FlowsUnavailable>;
    /** A new flow whose first draft is `definition`. */
    readonly create: (input: {
      readonly slug: FlowSlug;
      readonly title: string;
      readonly definition: Flow;
      readonly by: string;
      readonly at: number;
    }) => Effect.Effect<FlowSummary, FlowsUnavailable | FlowExists>;
    /** Writes the draft, making one if the flow has none. */
    readonly saveDraft: (
      edit: Edit & { readonly title: string; readonly definition: Flow },
    ) => Effect.Effect<FlowSummary, FlowsUnavailable | FlowNotFound | FlowConflict>;
    /** Freezes the draft as its version and makes that version alone live. */
    readonly publish: (
      edit: Edit,
    ) => Effect.Effect<FlowSummary, FlowsUnavailable | FlowNotFound | FlowConflict>;
    /**
     * What visitors get from now on: `rollback` for one earlier version alone, `variants` for an
     * A/B test. Every version named must be published.
     */
    readonly setLive: (
      edit: Edit & {
        readonly live: ReadonlyArray<LiveVariant>;
        readonly action: "rollback" | "variants";
      },
    ) => Effect.Effect<FlowSummary, FlowsUnavailable | FlowNotFound | FlowConflict>;
    /** Newest first; every flow when `slug` is absent. */
    readonly history: (
      slug: FlowSlug | undefined,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<FlowChange>, FlowsUnavailable>;
  }
>()("@billet/backend-flows/FlowStore") {}
