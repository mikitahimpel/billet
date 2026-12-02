import { Effect, Layer, Option } from "effect";
import type { FlowSlug } from "@billet/contracts-flows/flow";
import {
  type FlowChange,
  type FlowChangeAction,
  FlowStore,
  type FlowSummary,
  type StoredVersion,
} from "../src/flow-store.ts";
import { FlowConflict, FlowExists, FlowNotFound } from "../src/flows-error.ts";

interface Row {
  readonly summary: Omit<FlowSummary, "latest" | "hasDraft">;
  readonly versions: Map<number, StoredVersion>;
}

/** A `FlowStore` in memory, for tests of what sits on top of it. */
export const makeInMemoryFlowStore = (): FlowStore["Service"] => {
  const rows = new Map<string, Row>();
  const changes: Array<FlowChange> = [];

  const summaryOf = (row: Row): FlowSummary => {
    const versions = [...row.versions.values()];
    return {
      ...row.summary,
      latest: Math.max(
        0,
        ...versions.filter(({ status }) => status === "published").map(({ version }) => version),
      ),
      hasDraft: versions.some(({ status }) => status === "draft"),
    };
  };

  const log = (
    flow: string,
    action: FlowChangeAction,
    by: string,
    at: number,
    before: unknown,
    after: unknown,
  ) => changes.push({ id: changes.length + 1, flow, at, by, action, before, after });

  const editable = (
    slug: FlowSlug,
    expectedRevision: number,
  ): Effect.Effect<Row, FlowNotFound | FlowConflict> =>
    Effect.suspend((): Effect.Effect<Row, FlowNotFound | FlowConflict> => {
      const row = rows.get(slug);
      if (row === undefined) return Effect.fail(new FlowNotFound());
      if (row.summary.revision !== expectedRevision) {
        return Effect.fail(new FlowConflict({ slug, current: row.summary.revision }));
      }
      return Effect.succeed(row);
    });

  const touched = (row: Row, by: string, at: number, change: Partial<Row["summary"]> = {}) => {
    const next: Row = {
      summary: {
        ...row.summary,
        ...change,
        revision: row.summary.revision + 1,
        updatedAt: at,
        updatedBy: by,
      },
      versions: row.versions,
    };
    rows.set(row.summary.slug, next);
    return summaryOf(next);
  };

  return FlowStore.of({
    list: Effect.sync(() =>
      [...rows.values()].map(summaryOf).toSorted((a, b) => a.slug.localeCompare(b.slug)),
    ),
    find: (slug) => Effect.sync(() => Option.map(Option.fromNullishOr(rows.get(slug)), summaryOf)),
    versions: (slug) =>
      Effect.sync(() =>
        [...(rows.get(slug)?.versions.values() ?? [])]
          .toSorted((a, b) => b.version - a.version)
          .map(({ version, status, savedAt, savedBy }) => ({ version, status, savedAt, savedBy })),
      ),
    version: (slug, version) =>
      Effect.sync(() => Option.fromNullishOr(rows.get(slug)?.versions.get(version))),
    create: ({ slug, title, definition, by, at }) =>
      Effect.suspend(() => {
        if (rows.has(slug)) return Effect.fail(new FlowExists({ slug }));
        const row: Row = {
          summary: {
            slug,
            title,
            live: null,
            revision: 1,
            createdAt: at,
            createdBy: by,
            updatedAt: at,
            updatedBy: by,
          },
          versions: new Map([
            [1, { version: 1, status: "draft", definition, savedAt: at, savedBy: by }],
          ]),
        };
        rows.set(slug, row);
        log(slug, "create", by, at, null, { title, version: 1 });
        return Effect.succeed(summaryOf(row));
      }),
    saveDraft: ({ slug, title, definition, expectedRevision, by, at }) =>
      Effect.map(editable(slug, expectedRevision), (row) => {
        const number = summaryOf(row).latest + 1;
        const before = row.versions.get(number)?.definition ?? null;
        row.versions.set(number, {
          version: number,
          status: "draft",
          definition,
          savedAt: at,
          savedBy: by,
        });
        log(slug, "save", by, at, before, definition);
        return touched(row, by, at, { title });
      }),
    publish: ({ slug, expectedRevision, by, at }) =>
      Effect.flatMap(editable(slug, expectedRevision), (row) => {
        const number = summaryOf(row).latest + 1;
        const draft = row.versions.get(number);
        if (draft === undefined) return Effect.fail(new FlowNotFound());
        row.versions.set(number, { ...draft, status: "published", savedAt: at, savedBy: by });
        const live = [{ version: number, weight: 100 }];
        log(slug, "publish", by, at, row.summary.live, live);
        return Effect.succeed(touched(row, by, at, { live }));
      }),
    setLive: ({ slug, live, action, expectedRevision, by, at }) =>
      Effect.flatMap(editable(slug, expectedRevision), (row) => {
        const published = live.every(
          ({ version }) => row.versions.get(version)?.status === "published",
        );
        if (!published) return Effect.fail(new FlowNotFound());
        log(slug, action, by, at, row.summary.live, live);
        return Effect.succeed(touched(row, by, at, { live }));
      }),
    history: (slug, limit) =>
      Effect.sync(() =>
        changes
          .filter((change) => slug === undefined || change.flow === slug)
          .toReversed()
          .slice(0, limit),
      ),
  });
};

export const InMemoryFlowStore = (): Layer.Layer<FlowStore> =>
  Layer.effect(FlowStore, Effect.sync(makeInMemoryFlowStore));
