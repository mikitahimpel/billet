import { and, desc, eq, gt, gte, lte, sql } from "drizzle-orm";
import { Effect, Layer, Option, Schema } from "effect";
import { Answers } from "@billet/contracts-flows/answers";
import { OfferId } from "@billet/contracts-flows/offers";
import { StepEvent } from "@billet/contracts-flows/web-api";
import {
  type CountIncrement,
  FlowRunStore,
  type StoredCheckout,
  type StoredRun,
} from "@billet/backend-flows/flow-run-store";
import { FlowsUnavailable } from "@billet/backend-flows/flows-error";
import { spanMethods } from "@billet/backend-observability/span-methods";
import { atomically, type DirectoryDatabase, openDirectoryDatabase } from "./directory-database.ts";
import {
  flowCheckouts,
  flowClaimCodes,
  flowOptionDays,
  flowPartnerLinks,
  flowRuns,
  flowStepDays,
} from "./directory-schema.ts";

// A storage error can quote bound values, so nothing from it survives this label.
const guarded = <A, E>(effect: Effect.Effect<A, E>) =>
  Effect.mapError(
    effect,
    (cause) => new FlowsUnavailable({ reason: "directory-unavailable", cause }),
  );

export const FlowRunRow = Schema.Struct({
  runHash: Schema.String,
  flow: Schema.String,
  version: Schema.Int,
  role: Schema.Literals(["first", "partner"]),
  firstRunHash: Schema.NullOr(Schema.String),
  ageBand: Schema.Literals(["16-17", "18+"]),
  answers: Schema.fromJsonString(Answers),
  createdAt: Schema.Int,
  expiresAt: Schema.Int,
});

export const PartnerLinkRow = Schema.Struct({
  tokenHash: Schema.String,
  runHash: Schema.String,
  flow: Schema.String,
  version: Schema.Int,
  createdAt: Schema.Int,
  expiresAt: Schema.Int,
});

const WebPeriodRow = Schema.Struct({
  transactionId: Schema.String,
  purchasedAt: Schema.Int,
  expiresAt: Schema.Int,
  trial: Schema.Boolean,
  revokedAt: Schema.NullOr(Schema.Int),
});

export const FlowCheckoutRow = Schema.Struct({
  referenceHash: Schema.String,
  flow: Schema.String,
  version: Schema.Int,
  step: Schema.String,
  runHash: Schema.String,
  offer: OfferId,
  productId: Schema.String,
  adult: Schema.Literal(true),
  provider: Schema.String,
  status: Schema.Literals(["started", "paid", "ended"]),
  subscriptionId: Schema.NullOr(Schema.String),
  periods: Schema.fromJsonString(Schema.Array(WebPeriodRow)),
  autoRenew: Schema.Boolean,
  expiresAt: Schema.NullOr(Schema.Int),
  userId: Schema.NullOr(Schema.String),
  claimedAt: Schema.NullOr(Schema.Int),
  createdAt: Schema.Int,
  updatedAt: Schema.Int,
});

export const ClaimCodeRow = Schema.Struct({
  codeHash: Schema.String,
  referenceHash: Schema.String,
  createdAt: Schema.Int,
  expiresAt: Schema.Int,
});

export const StepDayRow = Schema.Struct({
  flow: Schema.String,
  version: Schema.Int,
  step: Schema.String,
  event: StepEvent,
  day: Schema.String,
  count: Schema.Int,
});

export const OptionDayRow = Schema.Struct({
  flow: Schema.String,
  version: Schema.Int,
  step: Schema.String,
  option: Schema.String,
  day: Schema.String,
  count: Schema.Int,
});

const decodeRuns = Schema.decodeUnknownEffect(Schema.Array(FlowRunRow));
const decodeLinks = Schema.decodeUnknownEffect(Schema.Array(PartnerLinkRow));
const decodeCheckouts = Schema.decodeUnknownEffect(Schema.Array(FlowCheckoutRow));
const decodeCodes = Schema.decodeUnknownEffect(Schema.Array(ClaimCodeRow));
const decodeStepCounts = Schema.decodeUnknownEffect(Schema.Array(StepDayRow));
const decodeOptionCounts = Schema.decodeUnknownEffect(Schema.Array(OptionDayRow));
const encodeAnswers = Schema.encodeSync(Schema.fromJsonString(Answers));
const encodePeriods = Schema.encodeSync(Schema.fromJsonString(Schema.Array(WebPeriodRow)));

const first = <A>(rows: ReadonlyArray<A>) => Option.fromNullishOr(rows[0]);

/** D1 binds at most 100 parameters per statement; a count row takes 6. */
const ROWS_PER_INSERT = 16;

const chunks = <A>(items: ReadonlyArray<A>, size: number): ReadonlyArray<ReadonlyArray<A>> =>
  Array.from({ length: Math.ceil(items.length / size) }, (_, index) =>
    items.slice(index * size, (index + 1) * size),
  );

const makeStore = (db: DirectoryDatabase): FlowRunStore["Service"] => {
  const runColumns = (run: StoredRun) => ({ ...run, answers: encodeAnswers(run.answers) });
  const checkoutColumns = (checkout: StoredCheckout) => ({
    ...checkout,
    periods: encodePeriods(checkout.periods),
  });

  const countSteps = (increments: ReadonlyArray<CountIncrement>) =>
    increments.length === 0
      ? Effect.void
      : Effect.asVoid(
          guarded(
            atomically(
              db,
              chunks(increments, ROWS_PER_INSERT).map((part) =>
                db
                  .insert(flowStepDays)
                  .values(part.map(({ key, ...rest }) => ({ ...rest, event: key })))
                  .onConflictDoUpdate({
                    target: [
                      flowStepDays.flow,
                      flowStepDays.version,
                      flowStepDays.step,
                      flowStepDays.event,
                      flowStepDays.day,
                    ],
                    set: { count: sql`${flowStepDays.count} + excluded.count` },
                  }),
              ),
            ),
          ),
        );

  const countOptions = (increments: ReadonlyArray<CountIncrement>) =>
    increments.length === 0
      ? Effect.void
      : Effect.asVoid(
          guarded(
            atomically(
              db,
              chunks(increments, ROWS_PER_INSERT).map((part) =>
                db
                  .insert(flowOptionDays)
                  .values(part.map(({ key, ...rest }) => ({ ...rest, option: key })))
                  .onConflictDoUpdate({
                    target: [
                      flowOptionDays.flow,
                      flowOptionDays.version,
                      flowOptionDays.step,
                      flowOptionDays.option,
                      flowOptionDays.day,
                    ],
                    set: { count: sql`${flowOptionDays.count} + excluded.count` },
                  }),
              ),
            ),
          ),
        );

  return FlowRunStore.of(
    spanMethods("FlowRunStore", {
      saveRun: (run) =>
        Effect.asVoid(
          guarded(
            db
              .insert(flowRuns)
              .values(runColumns(run))
              .onConflictDoUpdate({ target: flowRuns.runHash, set: runColumns(run) }),
          ),
        ),
      run: (runHash, now) =>
        guarded(
          db
            .select()
            .from(flowRuns)
            .where(and(eq(flowRuns.runHash, runHash), gt(flowRuns.expiresAt, now))),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeRuns(rows))),
          Effect.map(first),
        ),
      partnerRunOf: (firstRunHash, now) =>
        guarded(
          db
            .select()
            .from(flowRuns)
            .where(and(eq(flowRuns.firstRunHash, firstRunHash), gt(flowRuns.expiresAt, now)))
            .orderBy(desc(flowRuns.createdAt))
            .limit(1),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeRuns(rows))),
          Effect.map(first),
        ),
      deleteRun: (runHash) =>
        Effect.asVoid(
          guarded(
            atomically(db, [
              db.delete(flowRuns).where(eq(flowRuns.runHash, runHash)),
              db.delete(flowPartnerLinks).where(eq(flowPartnerLinks.runHash, runHash)),
            ]),
          ),
        ),
      saveLink: (link) => Effect.asVoid(guarded(db.insert(flowPartnerLinks).values(link))),
      link: (tokenHash, now) =>
        guarded(
          db
            .select()
            .from(flowPartnerLinks)
            .where(
              and(eq(flowPartnerLinks.tokenHash, tokenHash), gt(flowPartnerLinks.expiresAt, now)),
            ),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeLinks(rows))),
          Effect.map(first),
        ),
      countSteps,
      countOptions,
      stepCounts: (flow, fromDay) =>
        guarded(
          db
            .select()
            .from(flowStepDays)
            .where(and(eq(flowStepDays.flow, flow), gte(flowStepDays.day, fromDay))),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeStepCounts(rows))),
          Effect.map((rows) =>
            rows.map(({ version, step, event, day, count }) => ({
              version,
              step,
              event,
              day,
              count,
            })),
          ),
        ),
      optionCounts: (flow, fromDay) =>
        guarded(
          db
            .select()
            .from(flowOptionDays)
            .where(and(eq(flowOptionDays.flow, flow), gte(flowOptionDays.day, fromDay))),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeOptionCounts(rows))),
          Effect.map((rows) =>
            rows.map(({ version, step, option, day, count }) => ({
              version,
              step,
              option,
              day,
              count,
            })),
          ),
        ),
      saveCheckout: (checkout) =>
        Effect.asVoid(
          guarded(
            db
              .insert(flowCheckouts)
              .values(checkoutColumns(checkout))
              .onConflictDoUpdate({
                target: flowCheckouts.referenceHash,
                set: checkoutColumns(checkout),
              }),
          ),
        ),
      checkout: (referenceHash) =>
        guarded(
          db.select().from(flowCheckouts).where(eq(flowCheckouts.referenceHash, referenceHash)),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeCheckouts(rows))),
          Effect.map(first),
        ),
      checkoutsOfRun: (runHash) =>
        guarded(db.select().from(flowCheckouts).where(eq(flowCheckouts.runHash, runHash))).pipe(
          Effect.flatMap((rows) => guarded(decodeCheckouts(rows))),
        ),
      saveClaimCode: (code) =>
        Effect.asVoid(
          guarded(
            atomically(db, [
              db.delete(flowClaimCodes).where(eq(flowClaimCodes.referenceHash, code.referenceHash)),
              db.insert(flowClaimCodes).values(code),
            ]),
          ),
        ),
      claimCode: (codeHash, now) =>
        guarded(
          db
            .select()
            .from(flowClaimCodes)
            .where(and(eq(flowClaimCodes.codeHash, codeHash), gt(flowClaimCodes.expiresAt, now))),
        ).pipe(
          Effect.flatMap((rows) => guarded(decodeCodes(rows))),
          Effect.map(first),
        ),
      deleteClaimCode: (codeHash) =>
        Effect.asVoid(
          guarded(db.delete(flowClaimCodes).where(eq(flowClaimCodes.codeHash, codeHash))),
        ),
      purge: (now) =>
        Effect.asVoid(
          guarded(
            atomically(db, [
              db.delete(flowRuns).where(lte(flowRuns.expiresAt, now)),
              db.delete(flowPartnerLinks).where(lte(flowPartnerLinks.expiresAt, now)),
              db.delete(flowClaimCodes).where(lte(flowClaimCodes.expiresAt, now)),
            ]),
          ),
        ),
    }),
  );
};

/** Build it once per request, as `openDirectoryDatabase` asks. */
export const FlowRunStoreLive = (binding: D1Database): Layer.Layer<FlowRunStore> =>
  Layer.effect(FlowRunStore, Effect.map(openDirectoryDatabase(binding), makeStore));
