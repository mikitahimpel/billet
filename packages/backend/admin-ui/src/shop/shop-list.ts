import { shopPriceAt } from "@billet/contracts-domain/shop-catalog";
import { Schema } from "effect";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type { AdminShopItem, ShopChange } from "@billet/contracts-admin-api/shop";

export const StateFilter = Schema.Literals(["all", "active", "inactive"]);
export type StateFilter = typeof StateFilter.Type;

export const ShopColumn = Schema.Literals([
  "order",
  "name",
  "kind",
  "section",
  "rarity",
  "price",
  "deal",
  "state",
  "changed",
]);
export type ShopColumn = typeof ShopColumn.Type;

/** An item with its place on the shelf, which the list keeps while it is sorted otherwise. */
export interface ShopRow {
  readonly entry: AdminShopItem;
  readonly index: number;
}

/** What a pair pays at `now`: the sale price inside the sale, else the price. */
export const priceNow = (entry: AdminShopItem, now: number) => shopPriceAt(entry.item, now);

export const onSaleNow = (entry: AdminShopItem, now: number) =>
  entry.active && priceNow(entry, now) !== entry.item.price;

export type ShopState = "active" | "on-sale" | "inactive";

export const stateOf = (entry: AdminShopItem, now: number): ShopState => {
  if (!entry.active) return "inactive";
  return onSaleNow(entry, now) ? "on-sale" : "active";
};

export const shopStats = (items: ReadonlyArray<AdminShopItem>, now: number) => ({
  items: items.length,
  active: items.filter((entry) => entry.active).length,
  onSale: items.filter((entry) => onSaleNow(entry, now)).length,
});

export const dealText = (entry: AdminShopItem): string =>
  entry.item.deal === undefined ? "—" : `${Math.round(entry.item.deal.discount * 100)}% off`;

export const priceText = (entry: AdminShopItem, now: number): string =>
  entry.item.sale === undefined
    ? String(entry.item.price)
    : `${priceNow(entry, now)} (base ${entry.item.price})`;

const cellOf = (row: ShopRow, column: ShopColumn, now: number): Cell => {
  const { item, active, updatedAt } = row.entry;
  switch (column) {
    case "order":
      return row.index;
    case "name":
      return item.name;
    case "kind":
      return item.kind;
    case "section":
      return item.section;
    case "rarity":
      return item.rarity;
    case "price":
      return priceNow(row.entry, now);
    case "deal":
      return item.deal?.discount ?? 0;
    case "state":
      return active ? 1 : 0;
    case "changed":
      return updatedAt;
  }
};

export const visibleShopItems = (
  items: ReadonlyArray<AdminShopItem>,
  view: {
    readonly query: string;
    readonly state: StateFilter;
    readonly column: ShopColumn;
    readonly direction: SortDirection;
  },
  now: number,
): ReadonlyArray<ShopRow> =>
  sortRows(
    items
      .map((entry, index) => ({ entry, index }))
      .filter(({ entry }) => view.state === "all" || (view.state === "active") === entry.active)
      .filter(({ entry: { item } }) =>
        matchesQuery(`${item.id} ${item.name} ${item.kind} ${item.section}`, view.query),
      ),
    (row) => cellOf(row, view.column, now),
    view.direction,
  );

/** The shelf's ids with the item at `index` swapped one place by `by`, or null at either end. */
export const movedIds = (
  items: ReadonlyArray<AdminShopItem>,
  index: number,
  by: -1 | 1,
): ReadonlyArray<string> | null => {
  const ids = items.map((entry) => entry.item.id);
  const to = index + by;
  const here = ids[index];
  const there = ids[to];
  if (here === undefined || there === undefined) return null;
  ids[index] = there;
  ids[to] = here;
  return ids;
};

const priceIn = (snapshot: unknown): string => {
  if (typeof snapshot !== "object" || snapshot === null) return "—";
  const price = (snapshot as { readonly price?: unknown }).price;
  return typeof price === "number" ? String(price) : "—";
};

/** "100 → 80", read from the saved snapshots; "—" where there was none. */
export const priceChange = (change: ShopChange): string =>
  `${priceIn(change.before)} → ${priceIn(change.after)}`;

export const changesOf = (changes: ReadonlyArray<ShopChange>, id: string) =>
  changes.filter((change) => change.itemId === id);
