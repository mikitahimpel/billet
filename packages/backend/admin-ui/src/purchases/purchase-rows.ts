import { pairCell } from "../pairs/pair-cell.ts";
import { signed } from "../ui/format.ts";
import {
  cell,
  mono,
  monoCell,
  momentCell,
  numberCell,
  pill,
  type RecordCell,
  type RecordRow,
  text,
  textCell,
} from "../ui/records.ts";
import type {
  NotificationRow,
  PurchaseEntryRow,
  PurchaseRow,
} from "@billet/contracts-admin-api/operations";

/** The App Store's product ids all start with the bundle id; the panel shows the pack's name. */
const PRODUCT_PREFIX = /^com\.mikitahimpel\.billet\./;

export const packName = (productId: string): string => productId.replace(PRODUCT_PREFIX, "");

/** A `demo:<code>` owner is App Review's mock wallet, not a pair. */
export const ownerCell = (ownerId: string): RecordCell =>
  ownerId.startsWith("demo:") ? monoCell(ownerId) : pairCell(ownerId);

const STATUS_TONES: Readonly<Record<string, "good" | "warn">> = {
  credited: "good",
  refunded: "warn",
};

export interface PurchaseSummary {
  readonly count: number;
  readonly refunded: number;
  readonly flagged: number;
}

export const purchaseSummary = (purchases: ReadonlyArray<PurchaseRow>): PurchaseSummary => ({
  count: purchases.length,
  refunded: purchases.filter((p) => p.status === "refunded").length,
  flagged: purchases.filter((p) => p.flagged).length,
});

export const purchaseRow = (p: PurchaseRow): RecordRow => {
  const tone = STATUS_TONES[p.status];
  return {
    key: p.originalTransactionId,
    search: `${p.ownerId} ${p.productId} ${p.originalTransactionId} ${p.environment}`,
    tags: p.flagged ? [p.status, "flagged"] : [p.status],
    cells: [
      ownerCell(p.ownerId),
      cell(p.productId, mono(packName(p.productId))),
      numberCell(p.coins),
      cell(p.environment, pill(p.environment)),
      cell(
        p.status,
        pill(p.status, tone ?? "neutral"),
        ...(p.flagged ? [pill("flagged", "bad")] : []),
      ),
      monoCell(p.originalTransactionId),
      momentCell(p.purchasedAt, "exact"),
      momentCell(p.updatedAt, "relative"),
    ],
  };
};

export const ledgerRow = (e: PurchaseEntryRow): RecordRow => ({
  key: e.id,
  search: `${e.ownerId} ${e.id} ${e.productId}`,
  tags: [],
  cells: [
    ownerCell(e.ownerId),
    monoCell(e.id),
    cell(e.kind, pill(e.kind)),
    cell(e.amount, text(signed(e.amount))),
    momentCell(e.at, "exact"),
  ],
});

export const notificationRow = (n: NotificationRow): RecordRow => ({
  key: n.notificationUuid,
  search: `${n.type} ${n.subtype ?? ""} ${n.outcome} ${n.originalTransactionId ?? ""}`,
  tags: [],
  cells: [
    momentCell(n.receivedAt, "exact"),
    cell(n.type, mono(n.subtype === null ? n.type : `${n.type} · ${n.subtype}`)),
    textCell(n.environment),
    monoCell(n.originalTransactionId),
    cell(n.outcome, pill(n.outcome)),
  ],
});
