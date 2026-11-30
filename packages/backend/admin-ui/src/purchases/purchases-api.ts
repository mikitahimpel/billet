import { Query } from "@effect/ui";
import type {
  NotificationRow,
  PurchaseEntryRow,
  PurchaseRow,
} from "@billet/backend-admin/admin-data";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

/** The most the page asks for of each list; the stat tiles say "newest 500". */
export const PURCHASES_LIMIT = 500;

export const Purchase = Schema.Struct({
  originalTransactionId: Schema.String,
  ownerId: Schema.String,
  productId: Schema.String,
  coins: Schema.Number,
  environment: Schema.String,
  status: Schema.String,
  flagged: Schema.Boolean,
  purchasedAt: Schema.Number,
  updatedAt: Schema.Number,
});
export type Purchase = typeof Purchase.Type;

export const LedgerEntry = Schema.Struct({
  id: Schema.String,
  ownerId: Schema.String,
  kind: Schema.String,
  amount: Schema.Number,
  productId: Schema.String,
  at: Schema.Number,
});
export type LedgerEntry = typeof LedgerEntry.Type;

export const StoreNotification = Schema.Struct({
  notificationUuid: Schema.String,
  type: Schema.String,
  subtype: Schema.NullOr(Schema.String),
  environment: Schema.NullOr(Schema.String),
  originalTransactionId: Schema.NullOr(Schema.String),
  outcome: Schema.String,
  receivedAt: Schema.Number,
});
export type StoreNotification = typeof StoreNotification.Type;

/** `GET /admin/api/purchases`: read-only, refunds come from Apple. */
export const PurchasesAnswer = Schema.Struct({
  purchases: Schema.Array(Purchase),
  ledger: Schema.Array(LedgerEntry),
  notifications: Schema.Array(StoreNotification),
});
export type PurchasesAnswer = typeof PurchasesAnswer.Type;

export type PurchasesDecodes = Decodes<
  {
    readonly purchases: ReadonlyArray<PurchaseRow>;
    readonly ledger: ReadonlyArray<PurchaseEntryRow>;
    readonly notifications: ReadonlyArray<NotificationRow>;
  },
  PurchasesAnswer
>;

export class GetPurchases extends Query.Service<GetPurchases>()("admin/GetPurchases", {
  success: PurchasesAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, `/admin/api/purchases?limit=${PURCHASES_LIMIT}`, PurchasesAnswer);
    }),
  );
}
