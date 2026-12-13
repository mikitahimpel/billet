import { and, asc, desc, eq, sql } from "drizzle-orm";
import { Effect, Layer, Option, Schema } from "effect";
import { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import {
  type FlowChange,
  type FlowChangeAction,
  FlowStore,
  type FlowSummary,
  type StoredVersion,
} from "@billet/backend-flows/flow-store";
import {
  FlowConflict,
  FlowExists,
  FlowNotFound,
  FlowsUnavailable,
} from "@billet/backend-flows/flows-error";
import { spanMethods } from "@billet/backend-observability/span-methods";
import { atomically, type DirectoryDatabase, openDirectoryDatabase } from "./directory-database.ts";
import { flowChanges, flows, flowVersions } from "./directory-schema.ts";
import { LiveVariants } from "@billet/contracts-flows/live-variants";

// A storage error can quote bound values, so nothing from it survives this label.
const guarded = <A, E>(effect: Effect.Effect<A, E>) =>
  Effect.mapError(
    effect,
    (cause) => new FlowsUnavailable({ reason: "directory-unavailable", cause }),
  );

/** A `flows` row as stored; the summary adds `latest` and `hasDraft` from `flow_versions`. */
export const FlowRow = Schema.Struct({
  slug: FlowSlug,
  title: Schema.String,
  live: Schema.NullOr(Schema.fromJsonString(LiveVariants)),
  revision: Schema.Int,
  createdAt: Schema.Int,
  createdBy: Schema.String,
  updatedAt: Schema.Int,
  updatedBy: Schema.String,
});

const VersionStatus = Schema.Literals(["draft", "published"]);

export const FlowVersionRow = Schema.Struct({
  flow: Schema.String,
  version: Schema.Int,
  status: VersionStatus,
  definition: Schema.fromJsonString(Flow),
  savedAt: Schema.Int,
  savedBy: Schema.String,
});

export const FlowChangeRow = Schema.Struct({
  id: Schema.Int,
  flow: Schema.String,
  at: Schema.Int,
  by: Schema.String,
  action: Schema.Literals(["create", "save", "publish", "rollback", "variants"]),
  before: Schema.NullOr(Schema.fromJsonString(Schema.Unknown)),
  after: Schema.NullOr(Schema.fromJsonString(Schema.Unknown)),
});

const SummaryRow = Schema.Struct({ ...FlowRow.fields, latest: Schema.Int, hasDraft: Schema.Int });

const decodeSummaries = Schema.decodeUnknownEffect(Schema.Array(SummaryRow));
const decodeVersions = Schema.decodeUnknownEffect(Schema.Array(FlowVersionRow));
const decodeListed = Schema.decodeUnknownEffect(
  Schema.Array(
    Schema.Struct({
      version: Schema.Int,
      status: VersionStatus,
      savedAt: Schema.Int,
      savedBy: Schema.String,
    }),
  ),
);
const decodeChanges = Schema.decodeUnknownEffect(Schema.Array(FlowChangeRow));
const encodeFlow = Schema.encodeSync(Schema.fromJsonString(Flow));
const encodeLive = Schema.encodeSync(Schema.fromJsonString(LiveVariants));

const summaryOf = (row: typeof SummaryRow.Type): FlowSummary => ({
  ...row,
  hasDraft: row.hasDraft === 1,
});

/** A raw statement for `atomically`, for what Drizzle's builder cannot express. */
const statement = (query: string, params: ReadonlyArray<unknown>) => ({
  toSQL: () => ({ sql: query, params }),
});

/** True only once the flow row carries this exact change, so a lost race writes nothing more. */
const landed = `EXISTS (SELECT 1 FROM flows WHERE slug = ? AND revision = ? AND updated_at = ? AND updated_by = ?)`;

const makeStore = (db: DirectoryDatabase): FlowStore["Service"] => {
  const summaries = (slug?: FlowSlug) =>
    guarded(
      db
        .select({
          slug: flows.slug,
          title: flows.title,
          live: flows.live,
          revision: flows.revision,
          latest: sql<number>`coalesce((select max(${flowVersions.version}) from ${flowVersions} where ${flowVersions.flow} = ${flows.slug} and ${flowVersions.status} = 'published'), 0)`,
          hasDraft: sql<number>`exists(select 1 from ${flowVersions} where ${flowVersions.flow} = ${flows.slug} and ${flowVersions.status} = 'draft')`,
          createdAt: flows.createdAt,
          createdBy: flows.createdBy,
          updatedAt: flows.updatedAt,
          updatedBy: flows.updatedBy,
        })
        .from(flows)
        .where(slug === undefined ? undefined : eq(flows.slug, slug))
        .orderBy(asc(flows.slug)),
    ).pipe(
      Effect.flatMap((rows) => guarded(decodeSummaries(rows))),
      Effect.map((rows) => rows.map(summaryOf)),
    );

  const find = (slug: FlowSlug) =>
    Effect.map(summaries(slug), (found) => Option.fromNullishOr(found[0]));

  const log = (
    flow: string,
    action: FlowChangeAction,
    by: string,
    at: number,
    before: unknown,
    after: unknown,
    revision: number,
  ) =>
    statement(
      `INSERT INTO flow_changes (flow, at, by, action, before, after)
         SELECT ?, ?, ?, ?, ?, ? WHERE ${landed}`,
      [
        flow,
        at,
        by,
        action,
        before === null ? null : JSON.stringify(before),
        after === null ? null : JSON.stringify(after),
        flow,
        revision,
        at,
        by,
      ],
    );

  /** The flow as it stands, failing unless it is at `expectedRevision`. */
  const editable = (slug: FlowSlug, expectedRevision: number) =>
    Effect.gen(function* () {
      const found = yield* find(slug);
      if (Option.isNone(found)) return yield* new FlowNotFound();
      if (found.value.revision !== expectedRevision) {
        return yield* new FlowConflict({ slug, current: found.value.revision });
      }
      return found.value;
    });

  const bump = (slug: FlowSlug, expectedRevision: number, by: string, at: number, set: object) =>
    db
      .update(flows)
      .set({ ...set, revision: expectedRevision + 1, updatedAt: at, updatedBy: by })
      .where(and(eq(flows.slug, slug), eq(flows.revision, expectedRevision)));

  /** After a batch: the change landed, or another editor's did and this one is a conflict. */
  const confirmed = (slug: FlowSlug, revision: number, by: string, at: number) =>
    Effect.gen(function* () {
      const after = yield* find(slug);
      if (Option.isNone(after)) return yield* new FlowNotFound();
      const flow = after.value;
      if (flow.revision !== revision || flow.updatedAt !== at || flow.updatedBy !== by) {
        return yield* new FlowConflict({ slug, current: flow.revision });
      }
      return flow;
    });

  const version = (slug: FlowSlug, number: number) =>
    guarded(
      db
        .select()
        .from(flowVersions)
        .where(and(eq(flowVersions.flow, slug), eq(flowVersions.version, number))),
    ).pipe(
      Effect.flatMap((rows) => guarded(decodeVersions(rows))),
      Effect.map((rows): Option.Option<StoredVersion> => Option.fromNullishOr(rows[0])),
    );

  return FlowStore.of(
    spanMethods("FlowStore", {
      list: summaries(),
      find,
      versions: (slug) =>
        guarded(
          db
            .select({
              version: flowVersions.version,
              status: flowVersions.status,
              savedAt: flowVersions.savedAt,
              savedBy: flowVersions.savedBy,
            })
            .from(flowVersions)
            .where(eq(flowVersions.flow, slug))
            .orderBy(desc(flowVersions.version)),
        ).pipe(Effect.flatMap((rows) => guarded(decodeListed(rows)))),
      version,
      create: ({ slug, title, definition, by, at }) =>
        Effect.gen(function* () {
          if (Option.isSome(yield* find(slug))) return yield* new FlowExists({ slug });
          yield* guarded(
            atomically(db, [
              db.insert(flows).values({
                slug,
                title,
                live: null,
                revision: 1,
                createdAt: at,
                createdBy: by,
                updatedAt: at,
                updatedBy: by,
              }),
              db.insert(flowVersions).values({
                flow: slug,
                version: 1,
                status: "draft",
                definition: encodeFlow(definition),
                savedAt: at,
                savedBy: by,
              }),
              log(slug, "create", by, at, null, { title, version: 1 }, 1),
            ]),
          ).pipe(
            // Two creates of one slug at once: the later batch fails on the primary key.
            Effect.catch((error: FlowsUnavailable) =>
              Effect.flatMap(
                find(slug),
                (found): Effect.Effect<never, FlowExists | FlowsUnavailable> =>
                  Option.isSome(found) ? Effect.fail(new FlowExists({ slug })) : Effect.fail(error),
              ),
            ),
          );
          const made = yield* find(slug);
          if (Option.isNone(made)) {
            return yield* new FlowsUnavailable({ reason: "flow-not-written" });
          }
          return made.value;
        }),
      saveDraft: ({ slug, title, definition, expectedRevision, by, at }) =>
        Effect.gen(function* () {
          const flow = yield* editable(slug, expectedRevision);
          const number = flow.latest + 1;
          const before = yield* version(slug, number);
          const revision = expectedRevision + 1;
          yield* guarded(
            atomically(db, [
              bump(slug, expectedRevision, by, at, { title }),
              statement(
                `INSERT INTO flow_versions (flow, version, status, definition, saved_at, saved_by)
                   SELECT ?, ?, 'draft', ?, ?, ? WHERE ${landed}
                   ON CONFLICT (flow, version) DO UPDATE SET
                     definition = excluded.definition,
                     saved_at = excluded.saved_at,
                     saved_by = excluded.saved_by
                   WHERE flow_versions.status = 'draft'`,
                [slug, number, encodeFlow(definition), at, by, slug, revision, at, by],
              ),
              log(
                slug,
                "save",
                by,
                at,
                Option.match(before, { onNone: () => null, onSome: (found) => found.definition }),
                definition,
                revision,
              ),
            ]),
          );
          return yield* confirmed(slug, revision, by, at);
        }),
      publish: ({ slug, expectedRevision, by, at }) =>
        Effect.gen(function* () {
          const flow = yield* editable(slug, expectedRevision);
          const number = flow.latest + 1;
          if (!flow.hasDraft) return yield* new FlowNotFound();
          const live = [{ version: number, weight: 100 }];
          const revision = expectedRevision + 1;
          yield* guarded(
            atomically(db, [
              bump(slug, expectedRevision, by, at, { live: encodeLive(live) }),
              statement(
                `UPDATE flow_versions SET status = 'published', saved_at = ?, saved_by = ?
                   WHERE flow = ? AND version = ? AND status = 'draft' AND ${landed}`,
                [at, by, slug, number, slug, revision, at, by],
              ),
              log(slug, "publish", by, at, flow.live, live, revision),
            ]),
          );
          return yield* confirmed(slug, revision, by, at);
        }),
      setLive: ({ slug, live, action, expectedRevision, by, at }) =>
        Effect.gen(function* () {
          const flow = yield* editable(slug, expectedRevision);
          for (const { version: number } of live) {
            const found = yield* version(slug, number);
            if (Option.isNone(found) || found.value.status !== "published") {
              return yield* new FlowNotFound();
            }
          }
          const revision = expectedRevision + 1;
          yield* guarded(
            atomically(db, [
              bump(slug, expectedRevision, by, at, { live: encodeLive(live) }),
              log(slug, action, by, at, flow.live, live, revision),
            ]),
          );
          return yield* confirmed(slug, revision, by, at);
        }),
      history: (slug, limit) =>
        guarded(
          db
            .select()
            .from(flowChanges)
            .where(slug === undefined ? undefined : eq(flowChanges.flow, slug))
            .orderBy(desc(flowChanges.id))
            .limit(limit),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeChanges(rows))),
          Effect.map((rows): ReadonlyArray<FlowChange> => rows),
        ),
    }),
  );
};

/** Build it once per request, as `openDirectoryDatabase` asks. */
export const FlowStoreLive = (binding: D1Database): Layer.Layer<FlowStore> =>
  Layer.effect(FlowStore, Effect.map(openDirectoryDatabase(binding), makeStore));
