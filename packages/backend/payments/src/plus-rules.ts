import { Schema } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { ParcelId, plusProductOf } from "@billet/contracts-domain/plus";
import type { Parcel, PlusState } from "@billet/contracts-http-api/plus";
import type { StoredPeriod, StoredSubscription } from "./plus-repository.ts";

const decodeParcelId = Schema.decodeSync(ParcelId);

const iso = (millis: number) => new Date(millis).toISOString();

/** The same day `months` later, in UTC; a day the month lacks becomes its last day. */
export const addMonths = (at: number, months: number): number => {
  const date = new Date(at);
  const target = new Date(at);
  target.setUTCDate(1);
  target.setUTCMonth(date.getUTCMonth() + months);
  const lastDay = new Date(
    Date.UTC(target.getUTCFullYear(), target.getUTCMonth() + 1, 0),
  ).getUTCDate();
  target.setUTCDate(Math.min(date.getUTCDate(), lastDay));
  return target.getTime();
};

export interface DerivedParcel {
  readonly id: ParcelId;
  readonly arrived: number;
  readonly payer: UserId;
  readonly transactionId: string;
  readonly originalTransactionId: string;
}

/**
 * The parcels a paid period has brought by `now`: one for a month, one a month for a year,
 * whether or not anyone opened the app. A refunded period and a free trial bring none. Ids depend
 * only on the transaction, so asking twice never makes two.
 */
export const parcelsOfPeriod = (
  period: StoredPeriod,
  now: number,
): ReadonlyArray<DerivedParcel> => {
  const product = plusProductOf(period.productId);
  if (product === undefined || period.revokedAt !== null || period.trial) return [];
  return Array.from({ length: product.parcels }, (_, month) => month).flatMap((month) => {
    const arrived = addMonths(period.purchasedAt, month);
    if (arrived > now) return [];
    const id =
      product.parcels === 1
        ? `parcel:${period.transactionId}`
        : `parcel:${period.transactionId}:${month + 1}`;
    return [
      {
        id: decodeParcelId(id),
        arrived,
        payer: period.userId,
        transactionId: period.transactionId,
        originalTransactionId: period.originalTransactionId,
      },
    ];
  });
};

/** The period of `subscription` running at `now`, if any. */
const currentPeriod = (
  subscription: StoredSubscription,
  periods: ReadonlyArray<StoredPeriod>,
  now: number,
): StoredPeriod | undefined =>
  periods
    .filter(
      (period) =>
        period.originalTransactionId === subscription.originalTransactionId &&
        period.revokedAt === null &&
        period.purchasedAt <= now &&
        period.expiresAt > now,
    )
    // A paid period that starts the moment a trial is cut short is the one running.
    .toSorted((a, b) => b.purchasedAt - a.purchasedAt || Number(a.trial) - Number(b.trial))[0];

/** When the next parcel of a live subscription comes, if one is due. */
const nextParcelOf = (
  subscription: StoredSubscription,
  periods: ReadonlyArray<StoredPeriod>,
  now: number,
): number | undefined => {
  const product = plusProductOf(subscription.productId);
  if (product === undefined) return undefined;
  const current = currentPeriod(subscription, periods, now);
  // A trial's first parcel comes with the first paid period, if it renews into one.
  if (product.parcels === 1 || current?.trial === true) {
    return subscription.autoRenew && subscription.expiresAt > now
      ? subscription.expiresAt
      : undefined;
  }
  if (current === undefined) return undefined;
  for (let month = 1; month < product.parcels; month += 1) {
    const at = addMonths(current.purchasedAt, month);
    if (at > now) return at;
  }
  return subscription.autoRenew ? current.expiresAt : undefined;
};

type Live =
  | { readonly _tag: "Active"; readonly until: number }
  | { readonly _tag: "Ending"; readonly until: number }
  | { readonly _tag: "Grace" }
  | { readonly _tag: "Over" };

/** One subscription at `now`. Apple keeps the old `expiresAt` through a billing grace period. */
export const liveness = (subscription: StoredSubscription, now: number): Live => {
  if (subscription.revokedAt !== null) return { _tag: "Over" };
  if (subscription.expiresAt > now) {
    return subscription.autoRenew
      ? { _tag: "Active", until: subscription.expiresAt }
      : { _tag: "Ending", until: subscription.expiresAt };
  }
  if (subscription.graceUntil !== null && subscription.graceUntil > now) return { _tag: "Grace" };
  return { _tag: "Over" };
};

const rank = (live: Live): number => {
  switch (live._tag) {
    case "Active":
      return 3;
    case "Ending":
      return 2;
    case "Grace":
      return 1;
    case "Over":
      return 0;
  }
};

/** The member's best subscription and how it stands, when they have one that is not over. */
const bestOf = (subscriptions: ReadonlyArray<StoredSubscription>, now: number) =>
  subscriptions
    .map((subscription) => ({ subscription, live: liveness(subscription, now) }))
    .filter(({ live }) => live._tag !== "Over")
    .toSorted((a, b) => rank(b.live) - rank(a.live))[0];

export interface PairPlus {
  readonly state: PlusState;
  readonly parcels: ReadonlyArray<Parcel>;
  readonly opened: number;
  readonly nextParcel?: string;
  readonly bothPay: boolean;
}

export interface PlusFacts {
  readonly caller: UserId;
  /** The caller and, when paired, the partner. */
  readonly members: ReadonlyArray<UserId>;
  readonly subscriptions: ReadonlyArray<StoredSubscription>;
  readonly periods: ReadonlyArray<StoredPeriod>;
  /** The ids of parcels already opened, by any pair. */
  readonly opened: ReadonlySet<string>;
}

/** When a subscription began: its first period, a trial included. Ties go by id. */
const seniority = (periods: ReadonlyArray<StoredPeriod>) => {
  const began = new Map<string, number>();
  for (const period of periods) {
    const earlier = began.get(period.originalTransactionId);
    if (earlier === undefined || period.purchasedAt < earlier) {
      began.set(period.originalTransactionId, period.purchasedAt);
    }
  }
  return (one: string, other: string): boolean => {
    const a = began.get(one) ?? Number.POSITIVE_INFINITY;
    const b = began.get(other) ?? Number.POSITIVE_INFINITY;
    return a < b || (a === b && one < other);
  };
};

/**
 * One parcel a month for the pair, however many subscriptions its members hold (both partners,
 * or one person through two sources). A parcel of a subscription is not given while a subscription
 * that began earlier has a paid period running at its arrival; when that one stops, the next one's
 * parcels come again. Parcels already opened are never taken back.
 */
const withoutOverlaps = (
  parcels: ReadonlyArray<DerivedParcel>,
  periods: ReadonlyArray<StoredPeriod>,
): ReadonlyArray<DerivedParcel> => {
  const beganBefore = seniority(periods);
  const paid = periods.filter((period) => period.revokedAt === null && !period.trial);
  return parcels.filter(
    (parcel) =>
      !paid.some(
        (period) =>
          period.originalTransactionId !== parcel.originalTransactionId &&
          beganBefore(period.originalTransactionId, parcel.originalTransactionId) &&
          period.purchasedAt <= parcel.arrived &&
          parcel.arrived < period.expiresAt,
      ),
  );
};

/** Parcels of the members' Plus that wait to be opened, oldest first. */
export const waitingParcels = (facts: PlusFacts, now: number): ReadonlyArray<DerivedParcel> => {
  const periods = facts.periods.filter((period) => facts.members.includes(period.userId));
  const parcels = periods
    .flatMap((period) => parcelsOfPeriod(period, now))
    .filter((parcel) => !facts.opened.has(parcel.id));
  return withoutOverlaps(parcels, periods).toSorted(
    (a, b) => a.arrived - b.arrived || a.id.localeCompare(b.id),
  );
};

/**
 * The pair's Plus as `caller` sees it, the one rule for every source and however many
 * subscriptions there are: the caller's own best (active, then ending, then grace) wins; else the
 * partner's shows as `Shared`, with no plan or dates. A pair has Plus while either member has one
 * not over.
 */
export const pairPlus = (facts: PlusFacts, now: number): PairPlus => {
  const of = (user: UserId) => facts.subscriptions.filter(({ userId }) => userId === user);
  const partner = facts.members.find((member) => member !== facts.caller);
  const mine = bestOf(of(facts.caller), now);
  const theirs = partner === undefined ? undefined : bestOf(of(partner), now);
  const memberSubscriptions = facts.subscriptions.filter(({ userId }) =>
    facts.members.includes(userId),
  );
  const parcels = waitingParcels(facts, now).map(({ id, arrived }) => ({
    id,
    arrived: iso(arrived),
  }));
  const opened = facts.periods
    .filter((period) => facts.members.includes(period.userId))
    .flatMap((period) => parcelsOfPeriod(period, now))
    .filter((parcel) => facts.opened.has(parcel.id)).length;
  const base = { parcels, opened, bothPay: mine !== undefined && theirs !== undefined };

  if (mine !== undefined) {
    const product = plusProductOf(mine.subscription.productId);
    const plan = product?.plan ?? "monthly";
    const next = nextParcelOf(mine.subscription, facts.periods, now);
    const nextParcel = next === undefined ? {} : { nextParcel: iso(next) };
    switch (mine.live._tag) {
      case "Active":
        return {
          ...base,
          ...nextParcel,
          state:
            currentPeriod(mine.subscription, facts.periods, now)?.trial === true
              ? { _tag: "Trial", plan, endsOn: iso(mine.live.until) }
              : { _tag: "Active", plan, renewsOn: iso(mine.live.until) },
        };
      case "Ending":
        return {
          ...base,
          ...nextParcel,
          state: { _tag: "Ending", plan, until: iso(mine.live.until) },
        };
      case "Grace":
      case "Over":
        return { ...base, ...nextParcel, state: { _tag: "Grace", plan } };
    }
  }
  if (theirs !== undefined) return { ...base, state: { _tag: "Shared" } };
  return { ...base, state: memberSubscriptions.length > 0 ? { _tag: "Ended" } : { _tag: "None" } };
};
