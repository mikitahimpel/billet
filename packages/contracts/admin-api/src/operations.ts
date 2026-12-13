import { Schema } from "effect";
import { AppStatus } from "@billet/contracts-http-api/status";
import { Limit } from "./share.ts";

/** Version 0: never set. */
export const StoredAppStatus = Schema.Struct({
  status: AppStatus,
  version: Schema.Number,
  updatedAt: Schema.NullOr(Schema.Number),
  updatedBy: Schema.NullOr(Schema.String),
}).annotate({ identifier: "StoredAppStatus" });
export type StoredAppStatus = typeof StoredAppStatus.Type;

export const StatusHistoryQuery = { limit: Schema.optional(Limit(200)) };

export const StatusChange = Schema.Struct({
  version: Schema.Number,
  at: Schema.Number,
  by: Schema.String,
  status: AppStatus,
});
export type StatusChange = typeof StatusChange.Type;

export const StatusHistory = Schema.Struct({
  changes: Schema.Array(StatusChange),
}).annotate({ identifier: "StatusHistory" });
export type StatusHistory = typeof StatusHistory.Type;

export const PurchasesQuery = { limit: Schema.optional(Limit(1000)) };

/** `ownerId` is a pair id or `demo:<code>`. `flagged`: a refund left the wallet below 0. */
export const PurchaseRow = Schema.Struct({
  originalTransactionId: Schema.String,
  transactionId: Schema.String,
  ownerId: Schema.String,
  productId: Schema.String,
  coins: Schema.Number,
  environment: Schema.String,
  status: Schema.String,
  refunds: Schema.Number,
  flagged: Schema.Boolean,
  purchasedAt: Schema.Number,
  createdAt: Schema.Number,
  updatedAt: Schema.Number,
});
export type PurchaseRow = typeof PurchaseRow.Type;

export const PurchaseEntryRow = Schema.Struct({
  id: Schema.String,
  ownerId: Schema.String,
  kind: Schema.String,
  amount: Schema.Number,
  productId: Schema.String,
  at: Schema.Number,
});
export type PurchaseEntryRow = typeof PurchaseEntryRow.Type;

export const NotificationRow = Schema.Struct({
  notificationUuid: Schema.String,
  type: Schema.String,
  subtype: Schema.NullOr(Schema.String),
  environment: Schema.NullOr(Schema.String),
  originalTransactionId: Schema.NullOr(Schema.String),
  outcome: Schema.String,
  receivedAt: Schema.Number,
});
export type NotificationRow = typeof NotificationRow.Type;

export const Purchases = Schema.Struct({
  purchases: Schema.Array(PurchaseRow),
  ledger: Schema.Array(PurchaseEntryRow),
  notifications: Schema.Array(NotificationRow),
}).annotate({ identifier: "Purchases" });
export type Purchases = typeof Purchases.Type;

export const OnboardingStepStats = Schema.Struct({
  id: Schema.String,
  kind: Schema.String,
  title: Schema.String,
  /** Drawn by the app itself (coat, cat name, invite), not a served question. */
  native: Schema.Boolean,
  answered: Schema.Number,
  skipped: Schema.Number,
  skipRate: Schema.NullOr(Schema.Number),
  options: Schema.Array(
    Schema.Struct({ id: Schema.String, label: Schema.String, count: Schema.Number }),
  ),
  values: Schema.Array(Schema.Struct({ value: Schema.Number, count: Schema.Number })),
});
export type OnboardingStepStats = typeof OnboardingStepStats.Type;

export const OnboardingStats = Schema.Struct({
  version: Schema.String,
  accounts: Schema.Number,
  steps: Schema.Array(OnboardingStepStats),
  /** Answers to steps the catalogue no longer has. */
  retired: Schema.Array(Schema.Struct({ stepId: Schema.String, count: Schema.Number })),
}).annotate({ identifier: "OnboardingStats" });
export type OnboardingStats = typeof OnboardingStats.Type;
