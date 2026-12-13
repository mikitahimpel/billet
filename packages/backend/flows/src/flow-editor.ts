import { Clock, Context, Effect, Layer, Option } from "effect";
import type { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import { type FlowProblem, validateFlow } from "@billet/contracts-flows/validate-flow";
import { FlowRunStore } from "./flow-run-store.ts";
import { type FlowChange, FlowStore, type FlowSummary, type StoredVersion } from "./flow-store.ts";
import {
  type FlowConflict,
  type FlowExists,
  FlowHasProblems,
  FlowInvalid,
  FlowNotFound,
  type FlowsUnavailable,
} from "./flows-error.ts";
import { type StepTotals, stepTotals } from "./step-counts.ts";
import { type LiveVariant } from "@billet/contracts-flows/live-variants";

const DAY_MS = 86_400_000;
const TITLE_MAX = 80;

export interface FlowDetail {
  readonly flow: FlowSummary;
  /** What the editor opens: the draft, or the latest version when there is none. */
  readonly draft: {
    readonly definition: Flow;
    readonly saved: boolean;
    readonly problems: ReadonlyArray<FlowProblem>;
  };
  readonly versions: ReadonlyArray<Omit<StoredVersion, "definition">>;
}

export interface SavedDraft {
  readonly flow: FlowSummary;
  /** A draft may have problems while it is edited; it cannot be published with any. */
  readonly problems: ReadonlyArray<FlowProblem>;
}

export interface FlowCounts {
  readonly days: number;
  readonly steps: ReadonlyArray<StepTotals>;
}

interface Edit {
  readonly slug: FlowSlug;
  readonly expectedRevision: number;
  readonly by: string;
}

type EditFailure = FlowsUnavailable | FlowNotFound | FlowConflict | FlowInvalid;

const titleProblem = (title: string) =>
  title.trim().length === 0 || title.length > TITLE_MAX
    ? `A title has 1 to ${TITLE_MAX} characters.`
    : undefined;

/**
 * What the admin's Web flows page does to flows (docs/web-flows.md#the-admin-editor). A draft is
 * saved whatever `validateFlow` says, so it can be built step by step; a publish refuses one
 * with any problem.
 */
export class FlowEditor extends Context.Service<
  FlowEditor,
  {
    readonly list: Effect.Effect<ReadonlyArray<FlowSummary>, FlowsUnavailable>;
    readonly detail: (slug: FlowSlug) => Effect.Effect<FlowDetail, FlowsUnavailable | FlowNotFound>;
    readonly version: (
      slug: FlowSlug,
      version: number,
    ) => Effect.Effect<StoredVersion, FlowsUnavailable | FlowNotFound>;
    readonly create: (input: {
      readonly title: string;
      readonly definition: Flow;
      readonly by: string;
    }) => Effect.Effect<SavedDraft, FlowsUnavailable | FlowExists | FlowInvalid>;
    readonly saveDraft: (
      edit: Edit & { readonly title: string; readonly definition: Flow },
    ) => Effect.Effect<SavedDraft, EditFailure>;
    readonly publish: (edit: Edit) => Effect.Effect<FlowSummary, EditFailure | FlowHasProblems>;
    readonly rollback: (
      edit: Edit & { readonly version: number },
    ) => Effect.Effect<FlowSummary, EditFailure>;
    readonly setVariants: (
      edit: Edit & { readonly live: ReadonlyArray<LiveVariant> },
    ) => Effect.Effect<FlowSummary, EditFailure>;
    readonly counts: (
      slug: FlowSlug,
      days: number,
    ) => Effect.Effect<FlowCounts, FlowsUnavailable | FlowNotFound>;
    readonly history: (
      slug: FlowSlug | undefined,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<FlowChange>, FlowsUnavailable>;
  }
>()("@billet/backend-flows/FlowEditor") {
  static readonly layer: Layer.Layer<FlowEditor, never, FlowStore | FlowRunStore> = Layer.effect(
    FlowEditor,
    Effect.gen(function* () {
      const store = yield* FlowStore;
      const runs = yield* FlowRunStore;

      const summaryOf = (slug: FlowSlug) =>
        store.find(slug).pipe(
          Effect.flatMap(
            Option.match({
              onNone: () => Effect.fail(new FlowNotFound()),
              onSome: Effect.succeed,
            }),
          ),
        );

      const version = (slug: FlowSlug, number: number) =>
        store.version(slug, number).pipe(
          Effect.flatMap(
            Option.match({
              onNone: () => Effect.fail(new FlowNotFound()),
              onSome: Effect.succeed,
            }),
          ),
        );

      const checkedTitle = (title: string) => {
        const problem = titleProblem(title);
        return problem === undefined
          ? Effect.void
          : Effect.fail(new FlowInvalid({ message: problem }));
      };

      const sameSlug = (slug: FlowSlug, definition: Flow) =>
        definition.slug === slug
          ? Effect.void
          : Effect.fail(new FlowInvalid({ message: `The flow's slug stays ${slug}.` }));

      /** Every version named is published: a draft never reaches a visitor. */
      const checkedLive = (slug: FlowSlug, live: ReadonlyArray<LiveVariant>) =>
        Effect.gen(function* () {
          const published = new Set(
            (yield* store.versions(slug))
              .filter(({ status }) => status === "published")
              .map(({ version: number }) => number),
          );
          const unknown = live.filter(({ version: number }) => !published.has(number));
          if (unknown.length > 0) {
            const names = unknown.map(({ version: number }) => `v${number}`).join(", ");
            return yield* new FlowInvalid({ message: `${names} is not a published version.` });
          }
        });

      const detail = Effect.fn("FlowEditor.detail")(function* (slug: FlowSlug) {
        const flow = yield* summaryOf(slug);
        const versions = yield* store.versions(slug);
        const newest = versions[0];
        if (newest === undefined) return yield* new FlowNotFound();
        const opened = yield* version(slug, newest.version);
        return {
          flow,
          draft: {
            definition: opened.definition,
            saved: opened.status === "draft",
            problems: validateFlow(opened.definition),
          },
          versions,
        };
      });

      const create = Effect.fn("FlowEditor.create")(function* (input: {
        readonly title: string;
        readonly definition: Flow;
        readonly by: string;
      }) {
        yield* checkedTitle(input.title);
        const flow = yield* store.create({
          slug: input.definition.slug,
          title: input.title.trim(),
          definition: input.definition,
          by: input.by,
          at: yield* Clock.currentTimeMillis,
        });
        return { flow, problems: validateFlow(input.definition) };
      });

      const saveDraft = Effect.fn("FlowEditor.saveDraft")(function* (
        edit: Edit & { readonly title: string; readonly definition: Flow },
      ) {
        yield* checkedTitle(edit.title);
        yield* sameSlug(edit.slug, edit.definition);
        const flow = yield* store.saveDraft({
          ...edit,
          title: edit.title.trim(),
          at: yield* Clock.currentTimeMillis,
        });
        return { flow, problems: validateFlow(edit.definition) };
      });

      const publish = Effect.fn("FlowEditor.publish")(function* (edit: Edit) {
        const summary = yield* summaryOf(edit.slug);
        if (!summary.hasDraft) {
          return yield* new FlowInvalid({ message: "There is no draft to publish." });
        }
        const draft = yield* version(edit.slug, summary.latest + 1);
        const problems = validateFlow(draft.definition);
        if (problems.length > 0) return yield* new FlowHasProblems({ problems });
        // The revision check in the store refuses a publish if the draft changed since it was read.
        return yield* store.publish({ ...edit, at: yield* Clock.currentTimeMillis });
      });

      const rollback = Effect.fn("FlowEditor.rollback")(function* (
        edit: Edit & { readonly version: number },
      ) {
        const live = [{ version: edit.version, weight: 100 }];
        yield* checkedLive(edit.slug, live);
        return yield* store.setLive({
          ...edit,
          live,
          action: "rollback",
          at: yield* Clock.currentTimeMillis,
        });
      });

      const setVariants = Effect.fn("FlowEditor.setVariants")(function* (
        edit: Edit & { readonly live: ReadonlyArray<LiveVariant> },
      ) {
        yield* checkedLive(edit.slug, edit.live);
        return yield* store.setLive({
          ...edit,
          action: "variants",
          at: yield* Clock.currentTimeMillis,
        });
      });

      const counts = Effect.fn("FlowEditor.counts")(function* (slug: FlowSlug, days: number) {
        yield* summaryOf(slug);
        const now = yield* Clock.currentTimeMillis;
        const fromDay = new Date(now - (days - 1) * DAY_MS).toISOString().slice(0, 10);
        const stepRows = yield* runs.stepCounts(slug, fromDay);
        const optionRows = yield* runs.optionCounts(slug, fromDay);
        const counted = [...new Set(stepRows.map((row) => row.version))];
        const orders = new Map<number, ReadonlyArray<string>>();
        for (const number of counted) {
          const stored = yield* store.version(slug, number);
          orders.set(
            number,
            Option.match(stored, {
              onNone: () => [],
              onSome: ({ definition }) => definition.steps.map((step) => step.id),
            }),
          );
        }
        return {
          days,
          steps: stepTotals(stepRows, optionRows, (number) => orders.get(number) ?? []),
        };
      });

      return FlowEditor.of({
        list: store.list,
        detail,
        version,
        create,
        saveDraft,
        publish,
        rollback,
        setVariants,
        counts,
        history: store.history,
      });
    }),
  );
}
