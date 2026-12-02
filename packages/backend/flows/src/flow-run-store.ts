import { Context, type Effect, type Option } from "effect";
import type { Answers } from "@billet/contracts-flows/answers";
import type { OfferId } from "@billet/contracts-flows/offers";
import type { StepEvent } from "@billet/contracts-flows/web-api";
import type { FlowsUnavailable } from "./flows-error.ts";

/** Only these ranges may keep answers (`ageAccess(band).keepsAnswers`). */
export type KeepingAgeBand = "16-17" | "18+";

/**
 * A run's kept answers, under the SHA-256 of its token. `first` started the flow; `partner` came
 * through a partner link to `firstRunHash`.
 */
export interface StoredRun {
  readonly runHash: string;
  readonly flow: string;
  readonly version: number;
  readonly role: "first" | "partner";
  readonly firstRunHash: string | null;
  readonly ageBand: KeepingAgeBand;
  readonly answers: Answers;
  readonly createdAt: number;
  readonly expiresAt: number;
}

export interface PartnerLink {
  readonly tokenHash: string;
  readonly runHash: string;
  readonly flow: string;
  readonly version: number;
  readonly createdAt: number;
  readonly expiresAt: number;
}

/** A count to add for one day; `key` is the step event or the option chosen. */
export interface CountIncrement {
  readonly flow: string;
  readonly version: number;
  readonly step: string;
  readonly key: string;
  /** UTC `YYYY-MM-DD`. */
  readonly day: string;
  readonly count: number;
}

export interface StepCountRow {
  readonly version: number;
  readonly step: string;
  readonly event: StepEvent;
  readonly day: string;
  readonly count: number;
}

export interface OptionCountRow {
  readonly version: number;
  readonly step: string;
  readonly option: string;
  readonly day: string;
  readonly count: number;
}

/** One paid stretch of a web subscription: the first invoice or a renewal. */
export interface WebPeriod {
  readonly transactionId: string;
  readonly purchasedAt: number;
  readonly expiresAt: number;
  readonly trial: boolean;
  readonly revokedAt: number | null;
}

export type CheckoutStatus = "started" | "paid" | "ended";

/**
 * A checkout, under the SHA-256 of its reference. It holds the subscription until an app account
 * claims it; from then on `userId` names that account and every change is passed on to Plus.
 */
export interface StoredCheckout {
  readonly referenceHash: string;
  readonly flow: string;
  readonly version: number;
  /** The Paywall step it started from, where `paid` and `app-claimed` are counted. */
  readonly step: string;
  readonly runHash: string;
  readonly offer: OfferId;
  readonly productId: string;
  /** The buyer's own 18+ tick, always true: a checkout is never started without it. */
  readonly adult: true;
  /** `Mock`, or the provider's name once there is one. */
  readonly provider: string;
  readonly status: CheckoutStatus;
  readonly subscriptionId: string | null;
  readonly periods: ReadonlyArray<WebPeriod>;
  readonly autoRenew: boolean;
  readonly expiresAt: number | null;
  readonly userId: string | null;
  readonly claimedAt: number | null;
  readonly createdAt: number;
  readonly updatedAt: number;
}

export interface StoredClaimCode {
  readonly codeHash: string;
  readonly referenceHash: string;
  readonly createdAt: number;
  readonly expiresAt: number;
}

/**
 * What a run leaves on the server: kept answers, partner links, step and option counts, checkouts
 * and claim codes. Every token, reference and code is stored as its SHA-256 only. Reads skip what
 * has expired; `purge` deletes it. `test/flow-run-store-contract.ts` is the behaviour.
 */
export class FlowRunStore extends Context.Service<
  FlowRunStore,
  {
    /** Writes the run's answers, replacing any it kept before. */
    readonly saveRun: (run: StoredRun) => Effect.Effect<void, FlowsUnavailable>;
    readonly run: (
      runHash: string,
      now: number,
    ) => Effect.Effect<Option.Option<StoredRun>, FlowsUnavailable>;
    /** The latest partner run that answered through a link of `firstRunHash`. */
    readonly partnerRunOf: (
      firstRunHash: string,
      now: number,
    ) => Effect.Effect<Option.Option<StoredRun>, FlowsUnavailable>;
    /** Deletes the run's answers and the partner links it made; a partner's own answers stay. */
    readonly deleteRun: (runHash: string) => Effect.Effect<void, FlowsUnavailable>;
    readonly saveLink: (link: PartnerLink) => Effect.Effect<void, FlowsUnavailable>;
    readonly link: (
      tokenHash: string,
      now: number,
    ) => Effect.Effect<Option.Option<PartnerLink>, FlowsUnavailable>;
    /** Adds to `flow_step_days` (`key` is the event). */
    readonly countSteps: (
      increments: ReadonlyArray<CountIncrement>,
    ) => Effect.Effect<void, FlowsUnavailable>;
    /** Adds to `flow_option_days` (`key` is the option). */
    readonly countOptions: (
      increments: ReadonlyArray<CountIncrement>,
    ) => Effect.Effect<void, FlowsUnavailable>;
    /** From `fromDay` on, inclusive. */
    readonly stepCounts: (
      flow: string,
      fromDay: string,
    ) => Effect.Effect<ReadonlyArray<StepCountRow>, FlowsUnavailable>;
    readonly optionCounts: (
      flow: string,
      fromDay: string,
    ) => Effect.Effect<ReadonlyArray<OptionCountRow>, FlowsUnavailable>;
    /** Writes the whole checkout, creating it the first time. */
    readonly saveCheckout: (checkout: StoredCheckout) => Effect.Effect<void, FlowsUnavailable>;
    readonly checkout: (
      referenceHash: string,
    ) => Effect.Effect<Option.Option<StoredCheckout>, FlowsUnavailable>;
    readonly checkoutsOfRun: (
      runHash: string,
    ) => Effect.Effect<ReadonlyArray<StoredCheckout>, FlowsUnavailable>;
    /** Stores a code and deletes every earlier code of its checkout, in one batch. */
    readonly saveClaimCode: (code: StoredClaimCode) => Effect.Effect<void, FlowsUnavailable>;
    readonly claimCode: (
      codeHash: string,
      now: number,
    ) => Effect.Effect<Option.Option<StoredClaimCode>, FlowsUnavailable>;
    /** A claimed code is spent: it is deleted. */
    readonly deleteClaimCode: (codeHash: string) => Effect.Effect<void, FlowsUnavailable>;
    /** Deletes expired runs, links and codes. Checkouts stay, for accounting. */
    readonly purge: (now: number) => Effect.Effect<void, FlowsUnavailable>;
  }
>()("@billet/backend-flows/FlowRunStore") {}
