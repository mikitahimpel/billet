import { asc, count, countDistinct, desc, eq, gte, min } from "drizzle-orm";
import { Effect, Layer, Schema } from "effect";
import { AdminData, AdminUnavailable } from "@billet/backend-admin/admin-data";
import { MetricEventName } from "@billet/contracts-domain/metrics";
import { openDirectoryDatabase, type DirectoryDatabase } from "./directory-database.ts";
import {
  appStoreNotifications,
  economyDays,
  economyPairDays,
  appInstalls,
  eventDetails,
  onboardingAnswers,
  pairEvents,
  pairFlags,
  pairMembers,
  partnerReports,
  purchases,
  coinLedger,
  users,
} from "./directory-schema.ts";
import { spanMethods } from "@billet/backend-observability/span-methods";

// A storage error can quote bound values, so nothing from it survives this label.
const guarded = <A, E>(effect: Effect.Effect<A, E>) =>
  Effect.mapError(
    effect,
    (cause) => new AdminUnavailable({ reason: "directory-unavailable", cause }),
  );

const decodeEvents = Schema.decodeUnknownEffect(
  Schema.Array(
    Schema.Struct({
      pairId: Schema.String,
      userId: Schema.String,
      name: MetricEventName,
      day: Schema.String,
      count: Schema.Int,
      firstAt: Schema.Int,
      lastAt: Schema.Int,
      appVersion: Schema.NullOr(Schema.String),
      os: Schema.NullOr(Schema.String),
    }),
  ),
);

const makeAdminData = (db: DirectoryDatabase): AdminData["Service"] =>
  AdminData.of(
    spanMethods("AdminData", {
      // Only the columns the funnel needs.
      events: guarded(
        db
          .select({
            pairId: pairEvents.pairId,
            userId: pairEvents.userId,
            name: pairEvents.name,
            day: pairEvents.day,
            count: pairEvents.count,
            firstAt: pairEvents.firstAt,
            lastAt: pairEvents.lastAt,
            appVersion: pairEvents.appVersion,
            os: pairEvents.os,
          })
          .from(pairEvents)
          .orderBy(asc(pairEvents.day))
          .pipe(Effect.flatMap(decodeEvents)),
      ),
      details: guarded(
        db
          .select({
            name: eventDetails.name,
            detail: eventDetails.detail,
            day: eventDetails.day,
            count: eventDetails.count,
            total: eventDetails.total,
          })
          .from(eventDetails)
          .orderBy(asc(eventDetails.day)),
      ),
      installs: guarded(
        db
          .select({
            day: appInstalls.day,
            referrer: appInstalls.referrer,
            campaign: appInstalls.campaign,
            storefront: appInstalls.storefront,
            count: count(),
          })
          .from(appInstalls)
          .groupBy(
            appInstalls.day,
            appInstalls.referrer,
            appInstalls.campaign,
            appInstalls.storefront,
          )
          .orderBy(asc(appInstalls.day)),
      ),
      assignments: guarded(
        db
          .select({
            pairId: pairFlags.pairId,
            experimentKey: pairFlags.experimentKey,
            variant: pairFlags.variant,
          })
          .from(pairFlags),
      ),
      // A count, never the rows: the users table holds the Apple subject.
      userCount: guarded(
        db
          .select({ total: count() })
          .from(users)
          .pipe(Effect.map((rows) => rows[0]?.total ?? 0)),
      ),
      purchases: (limit) =>
        guarded(
          Effect.all([
            db.select().from(purchases).orderBy(desc(purchases.createdAt)).limit(limit),
            db
              .select({
                id: coinLedger.id,
                ownerId: coinLedger.ownerId,
                kind: coinLedger.kind,
                amount: coinLedger.amount,
                productId: coinLedger.productId,
                at: coinLedger.at,
              })
              .from(coinLedger)
              .orderBy(desc(coinLedger.at), desc(coinLedger.id))
              .limit(limit),
            db
              .select()
              .from(appStoreNotifications)
              .orderBy(desc(appStoreNotifications.receivedAt))
              .limit(limit),
          ]),
        ).pipe(
          Effect.map(([rows, ledger, notifications]) => ({
            purchases: rows.map((row) => ({ ...row, flagged: row.flagged === 1 })),
            ledger,
            notifications,
          })),
        ),
      economy: (since) =>
        guarded(
          Effect.all([
            db.select().from(economyDays).where(gte(economyDays.day, since)),
            db.select().from(economyPairDays).where(gte(economyPairDays.day, since)),
          ]),
        ).pipe(Effect.map(([days, pairDays]) => ({ days, pairDays }))),
      // Never `text`: what a person typed stays in the table.
      onboarding: guarded(
        Effect.all([
          db
            .select({
              stepId: onboardingAnswers.stepId,
              kind: onboardingAnswers.kind,
              optionIds: onboardingAnswers.optionIds,
              value: onboardingAnswers.value,
            })
            .from(onboardingAnswers),
          db.select({ accounts: countDistinct(onboardingAnswers.userId) }).from(onboardingAnswers),
        ]),
      ).pipe(
        Effect.map(([rows, [total]]) => ({
          rows: rows.map((row) => ({
            ...row,
            optionIds:
              row.optionIds === null ? [] : (JSON.parse(row.optionIds) as ReadonlyArray<string>),
          })),
          accounts: total?.accounts ?? 0,
        })),
      ),
      reports: (limit) =>
        guarded(
          Effect.all([
            db.select().from(partnerReports).orderBy(desc(partnerReports.createdAt)).limit(limit),
            db.select({ total: count() }).from(partnerReports),
          ]),
        ).pipe(Effect.map(([reports, [row]]) => ({ reports, total: row?.total ?? 0 }))),
      pair: (pairId) =>
        guarded(
          db
            .select({ members: count(), pairedAt: min(pairMembers.createdAt) })
            .from(pairMembers)
            .where(eq(pairMembers.pairId, pairId))
            .pipe(
              Effect.map((rows) => ({
                members: rows[0]?.members ?? 0,
                pairedAt: rows[0]?.pairedAt ?? null,
              })),
            ),
        ),
    }),
  );

/** Build it once per request, as `openDirectoryDatabase` asks. */
export const AdminDataLive = (binding: D1Database): Layer.Layer<AdminData> =>
  Layer.effect(AdminData, Effect.map(openDirectoryDatabase(binding), makeAdminData));
