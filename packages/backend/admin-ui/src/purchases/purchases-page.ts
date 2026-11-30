import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { StatGrid, StatTile } from "../ui/chart.ts";
import { Banner } from "../ui/field.ts";
import { formatNumber } from "../ui/format.ts";
import { RecordTable } from "../ui/record-table.ts";
import { ALL, column } from "../ui/records.ts";
import { PageSection } from "../ui/section.ts";
import { ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { ledgerRow, notificationRow, purchaseRow, purchaseSummary } from "./purchase-rows.ts";
import { GetPurchases, PURCHASES_LIMIT } from "./purchases-api.ts";
import { pageTitle } from "../ui/page-title.ts";

export const PurchasesPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const PurchasesPageDef = Html.component({
  name: "PurchasesPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({}),
  message: PurchasesPageMessage,
  queries: { purchases: { query: GetPurchases, args: () => ({}) } },
});

const PURCHASE_COLUMNS = [
  column("Owner"),
  column("Pack"),
  column("Coins", { numeric: true }),
  column("Environment", { optional: true }),
  column("Status"),
  column("Transaction", { optional: true }),
  column("Bought"),
  column("Updated", { optional: true }),
];
const BOUGHT_COLUMN = 6;

const LEDGER_COLUMNS = [
  column("Owner"),
  column("Entry", { optional: true }),
  column("Kind"),
  column("Amount", { numeric: true }),
  column("When"),
];
const LEDGER_WHEN_COLUMN = 4;

const NOTIFICATION_COLUMNS = [
  column("Received"),
  column("Type"),
  column("Environment", { optional: true }),
  column("Transaction", { optional: true }),
  column("Outcome"),
];

const STATUS_SEGMENTS = [
  { value: ALL, label: "All" },
  { value: "credited", label: "Credited" },
  { value: "refunded", label: "Refunded" },
  { value: "flagged", label: "Flagged" },
];

const pageHead = PurchasesPageDef.fragment((h) =>
  h.header
    .class("page-head")
    .children(
      h.div.children(
        pageTitle(h).children("Purchases"),
        h.p.children(
          "Coin packs bought through the App Store, and on dev the mock ones. Read-only: refunds come from Apple.",
        ),
      ),
    ),
);

/** Coin packs, the coin ledger and Apple's notifications. Nothing here writes. */
export const PurchasesPage = PurchasesPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const { purchases } = h.queries;
    const { now } = h.props;
    if (AsyncResult.isFailure(purchases)) {
      return h.div.children(
        pageHead(h),
        ErrorState(h, {
          status: failedStatus(purchases),
          what: "the purchases",
          onRetry: PurchasesPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        }),
      );
    }
    if (!AsyncResult.isSuccess(purchases)) {
      return h.div.children(
        pageHead(h),
        h.div
          .class("stack")
          .children(LoadingBlock(h, "Loading purchases"), LoadingBlock(h, "Loading the ledger")),
      );
    }
    const answer = purchases.value;
    const summary = purchaseSummary(answer.purchases);
    const flaggedWord = summary.flagged === 1 ? "purchase" : "purchases";

    return h.div.children(
      pageHead(h),
      StatGrid(h)
        .class("fitted")
        .children(
          StatTile(h, {
            label: "Purchases",
            value: formatNumber(summary.count),
            hint: `newest ${PURCHASES_LIMIT}`,
          }),
          StatTile(h, { label: "Refunded", value: formatNumber(summary.refunded) }),
          StatTile(h, {
            label: "Flagged",
            value: formatNumber(summary.flagged),
            hint: "a refund took back less than the pack",
          }),
        ),
      summary.flagged > 0 &&
        Banner(h, {
          tone: "warn",
          children: [
            h.strong.children(`${summary.flagged} flagged ${flaggedWord}`),
            h.p.children(
              "The pair had fewer coins than the refund, so the balance stopped at 0. Check them by hand.",
            ),
          ],
        }),
      PageSection(h, {
        title: "Purchases",
        description: "One row per App Store original transaction; each is credited once.",
        children: [
          RecordTable(h, {
            key: "purchases",
            props: {
              caption: "Purchases",
              noun: "purchases",
              columns: PURCHASE_COLUMNS,
              rows: answer.purchases.map(purchaseRow),
              now,
              sortColumn: BOUGHT_COLUMN,
              sortDirection: "descending",
              placeholder: "Search owner, pack, transaction or environment",
              filter: { label: "Status", segments: STATUS_SEGMENTS },
              emptyTitle: "No purchases yet",
              emptyBody: "A pack bought in the app appears here once it is credited.",
            },
          }),
        ],
      }),
      PageSection(h, {
        title: "Coin ledger",
        description:
          "Every change to a balance, newest first. A balance is the sum of its entries.",
        children: [
          RecordTable(h, {
            key: "ledger",
            props: {
              caption: "Coin ledger",
              noun: "entries",
              columns: LEDGER_COLUMNS,
              rows: answer.ledger.map(ledgerRow),
              now,
              sortColumn: LEDGER_WHEN_COLUMN,
              sortDirection: "descending",
              placeholder: "Search owner, entry or pack",
              filter: null,
              emptyTitle: "The ledger is empty",
              emptyBody: null,
            },
          }),
        ],
      }),
      PageSection(h, {
        title: "App Store notifications",
        description:
          "What Apple told the server, and what was done. Consumption requests are not answered yet.",
        children: [
          RecordTable(h, {
            key: "notifications",
            props: {
              caption: "App Store notifications",
              noun: "notifications",
              columns: NOTIFICATION_COLUMNS,
              rows: answer.notifications.map(notificationRow),
              now,
              sortColumn: 0,
              sortDirection: "descending",
              placeholder: "Search type, outcome or transaction",
              filter: null,
              emptyTitle: "No notifications yet",
              emptyBody: "Apple sends them to /v1/appstore/notifications.",
            },
          }),
        ],
      }),
    );
  },
});
