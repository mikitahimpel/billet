import { Command, UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html, HtmlCommand, HtmlSubscription } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import { Badge } from "../ui/badge.ts";
import { StatGrid, StatTile } from "../ui/chart.ts";
import { formatNumber } from "../ui/format.ts";
import { Icon } from "../ui/icons.ts";
import { PageSection } from "../ui/section.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { Segmented, SkeletonRows, SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { AdminClient } from "../ui/admin-client.ts";
import { ListShopItems, type OrderOutcome, putShopOrder, ShopTag } from "./shop-api.ts";
import {
  dealText,
  movedIds,
  priceText,
  ShopColumn,
  type ShopRow,
  shopStats,
  StateFilter,
  stateOf,
  visibleShopItems,
} from "./shop-list.ts";
import { pageTitle } from "../ui/page-title.ts";

export const ShopPageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedState: { value: StateFilter },
  ClickedColumn: { column: ShopColumn },
  ClickedMove: { index: Schema.Number, by: Schema.Literals([-1, 1]) },
  CompletedMove: { failed: Schema.NullOr(Schema.Number) },
  PressedSlash: {},
  CompletedFocusSearch: {},
  ClickedClearFilters: {},
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
  ClickedRetry: {},
});

export class MoveShopItems extends Command.Service<MoveShopItems>()("admin/MoveShopItems", {
  args: { ids: Schema.Array(Schema.String) },
  success: ShopPageMessage,
  mode: "queue",
  invalidates: () => [ShopTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ ids }) =>
        putShopOrder(ids).pipe(
          Effect.provideService(AdminClient, admin),
          Effect.map((outcome: OrderOutcome) =>
            ShopPageMessage.CompletedMove({
              failed: outcome._tag === "Done" ? null : outcome.status,
            }),
          ),
        );
    }),
  );
}

const ToastTimer = Command.make("ShopToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(ShopPageMessage.ExpiredToast({ id })),
);

const SearchRef = Html.ref("ShopSearch", "input");

const COLUMNS: ReadonlyArray<{
  readonly column: ShopColumn;
  readonly label: string;
  readonly numeric?: true;
  readonly optional?: true;
}> = [
  { column: "order", label: "Order", numeric: true },
  { column: "name", label: "Item" },
  { column: "kind", label: "Kind", optional: true },
  { column: "section", label: "Shelf", optional: true },
  { column: "rarity", label: "Rarity", optional: true },
  { column: "price", label: "Price", numeric: true },
  { column: "deal", label: "Deals", optional: true },
  { column: "state", label: "State" },
  { column: "changed", label: "Changed", optional: true },
];

/** Prices, discounts and dates read largest first on a first click; the order reads 1 up. */
const DESCENDING_FIRST: ReadonlySet<ShopColumn> = new Set(["price", "deal", "changed"]);

const STATES: ReadonlyArray<readonly [StateFilter, string]> = [
  ["all", "All"],
  ["active", "Active"],
  ["inactive", "Inactive"],
];

const ShopPageDef = Html.component({
  name: "ShopPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({
    query: Schema.String,
    state: StateFilter,
    column: ShopColumn,
    direction: SortDirection,
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: ShopPageMessage,
  queries: { items: { query: ListShopItems, args: () => ({}) } },
});

const stateBadge = ShopPageDef.fragment((h, row: ShopRow) => {
  switch (stateOf(row.entry, h.props.now)) {
    case "inactive":
      return Badge(h, { tone: "neutral", text: "inactive" }).class("outline");
    case "on-sale":
      return Badge(h, { tone: "warn", text: "on sale", dot: true });
    case "active":
      return Badge(h, { tone: "good", text: "active", dot: true });
  }
});

const shopRow = ShopPageDef.fragment(
  (h, row: ShopRow, last: number, busy: boolean, sortedByOrder: boolean) => {
    const { item, updatedAt, updatedBy } = row.entry;
    const { now } = h.props;
    return h.tr
      .key(item.id)
      .class("linked", !row.entry.active && "inactive")
      .children(
        h.td.class("num").children(String(row.index + 1)),
        h.td.children(
          h.a
            .class("row-link")
            .attr("href", AdminRoute.print(AdminRoute.ShopItem({ params: { id: item.id } })))
            .children(item.name),
          h.span.class("cell-sub", "mono").children(item.id),
        ),
        h.td.class("optional").children(Badge(h, { tone: "neutral", text: item.kind })),
        h.td.class("optional").children(item.section),
        h.td.class("optional").children(item.rarity),
        h.td.class("num").children(priceText(row.entry, now)),
        h.td.class("optional").children(dealText(row.entry)),
        h.td.children(stateBadge(h, row)),
        h.td
          .class("optional")
          .children(
            h.span.attr("title", exactTime(updatedAt)).children(relativeTime(updatedAt, now)),
            h.span.class("cell-sub").children(`by ${updatedBy}`),
          ),
        h.td.children(
          h.span.class("move").children(
            h.button
              .attr("type", "button")
              .class("button", "ghost", "small", "icon-only")
              .attr("aria-label", `Move ${item.name} up`)
              .attr("title", sortedByOrder ? "Move up" : "Sort by Order to move items")
              .disabled(busy || !sortedByOrder || row.index === 0)
              .on("click", ShopPageMessage.ClickedMove({ index: row.index, by: -1 }))
              .children(Icon(h, "chevronUp")),
            h.button
              .attr("type", "button")
              .class("button", "ghost", "small", "icon-only")
              .attr("aria-label", `Move ${item.name} down`)
              .attr("title", sortedByOrder ? "Move down" : "Sort by Order to move items")
              .disabled(busy || !sortedByOrder || row.index === last)
              .on("click", ShopPageMessage.ClickedMove({ index: row.index, by: 1 }))
              .children(Icon(h, "chevronDown")),
          ),
        ),
      );
  },
);

export const ShopPage = ShopPageDef.make({
  init: () => ({
    query: "",
    state: "all",
    column: "order",
    direction: "ascending",
    toast: null,
    toastCount: 0,
  }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedState: ($, { value }) => $.evolve({ state: value }),
    ClickedColumn: ($, { column }) => {
      const first: SortDirection = DESCENDING_FIRST.has(column) ? "descending" : "ascending";
      const flipped: SortDirection = $.model.direction === "ascending" ? "descending" : "ascending";
      return $.evolve({ column, direction: $.model.column === column ? flipped : first });
    },
    ClickedMove: ($, { index, by }) => {
      const items = $.queries.items;
      if (!AsyncResult.isSuccess(items)) return $.model;
      const ids = movedIds(items.value, index, by);
      return ids === null ? $.model : $.run(MoveShopItems.make({ ids }));
    },
    CompletedMove: ($, { failed }) => {
      if (failed === null) return $.model;
      const id = $.model.toastCount + 1;
      return $.evolve({
        toastCount: id,
        toast: {
          id,
          tone: "bad",
          title: "Couldn't move the item",
          detail: writeFailureText(failed),
        },
      }).run(ToastTimer.make({ id }));
    },
    PressedSlash: ($) =>
      $.run(HtmlCommand.focus(SearchRef, () => ShopPageMessage.CompletedFocusSearch())),
    CompletedFocusSearch: ($) => $.model,
    ClickedClearFilters: ($) => $.evolve({ query: "", state: "all" }),
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  subscriptions: () => [
    HtmlSubscription.shortcuts([{ key: "/", message: ShopPageMessage.PressedSlash() }]),
  ],
  view: (h, model) => {
    const result = h.queries.items;
    const { now } = h.props;
    const items = AsyncResult.isSuccess(result) ? result.value : [];
    const rows = visibleShopItems(items, model, now);
    const stats = shopStats(items, now);
    const busy = h.isRunning(MoveShopItems);
    const sortedByOrder = model.column === "order" && model.direction === "ascending";

    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map(({ column, label, numeric, optional }) =>
          SortHeader(h, {
            label,
            sorted: model.column === column ? model.direction : null,
            numeric: numeric === true,
            optional: optional === true,
            onClick: ShopPageMessage.ClickedColumn({ column }),
          }).key(column),
        ),
        h.th.attr("scope", "col").children("Move"),
      ),
    );

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => ShopPageMessage.UpdatedQuery({ value }),
        })
          .ref(SearchRef)
          .class("input")
          .attr("type", "search")
          .attr("aria-label", "Search items")
          .attr("aria-keyshortcuts", "/")
          .attr("placeholder", "Search id, name, kind or shelf"),
        model.query === "" && h.kbd.attr("aria-hidden", "true").children("/"),
      ),
      Segmented(h, {
        name: "state",
        label: "State",
        value: model.state,
        segments: STATES.map(([value, label]) => ({
          value,
          label,
          count: AsyncResult.isSuccess(result)
            ? items.filter((entry) => value === "all" || (value === "active") === entry.active)
                .length
            : undefined,
        })),
        onPick: (value) => ShopPageMessage.PickedState({ value }),
      }),
      AsyncResult.isSuccess(result) &&
        h.span
          .class("count")
          .attr("aria-live", "polite")
          .children(
            rows.length === items.length
              ? `${items.length} items`
              : `${rows.length} of ${items.length}`,
          ),
    );

    const table = () => {
      if (AsyncResult.isFailure(result)) {
        return ErrorState(h, {
          what: "the shop",
          status: failedStatus(result),
          onRetry: ShopPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(result)) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading the shop"),
              head,
              SkeletonRows(h, COLUMNS.length + 1),
            ),
        );
      }
      if (items.length === 0) {
        return EmptyState(h, {
          icon: "inbox",
          boxed: true,
          title: "No items",
          body: "Create the first one.",
        });
      }
      return TableFrame(h).children(
        h.table
          .class("data", "shop-table")
          .attr("aria-busy", busy ? "true" : "false")
          .children(
            h.caption.class("visually-hidden").children("Shop items, in shelf order"),
            head,
            h.tbody.children(
              rows.map((row) => shopRow(h, row, items.length - 1, busy, sortedByOrder)),
            ),
          ),
        rows.length === 0 &&
          EmptyState(h, {
            icon: "search",
            title: "No matches",
            body:
              model.query === ""
                ? "No item is in this state."
                : `Nothing matches “${model.query.trim()}”.`,
            actions: [
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", ShopPageMessage.ClickedClearFilters())
                .children("Clear filters"),
            ],
          }),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Shop"),
            h.p.children(
              "What the shop sells and for how much. The app fetches this on opening the shop; an item made inactive disappears from the shelves but stays owned by every pair that bought it.",
            ),
          ),
          h.div
            .class("actions")
            .children(
              h.a
                .class("button", "primary")
                .attr("href", AdminRoute.print(AdminRoute.ShopNew()))
                .children(Icon(h, "plus"), "New item"),
            ),
        ),
      AsyncResult.isSuccess(result) &&
        StatGrid(h)
          .class("fitted")
          .children(
            StatTile(h, { label: "Items", value: formatNumber(stats.items, 0) }),
            StatTile(h, { label: "Active", value: formatNumber(stats.active, 0) }),
            StatTile(h, { label: "On sale now", value: formatNumber(stats.onSale, 0) }),
          ),
      PageSection(h, {
        title: "Items",
        description:
          "In shelf order. The arrows move an item one place; the order is what the app shows.",
        children: [toolbar, table()],
      }),
      ToastRegion(h, { toast: model.toast, onDismiss: ShopPageMessage.ClickedDismissToast() }),
    );
  },
});
