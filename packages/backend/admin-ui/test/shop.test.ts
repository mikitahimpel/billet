import { Result } from "effect";
import { describe, expect, it } from "vitest";
import type { AdminShopItem } from "@billet/contracts-admin-api/shop";
import { formOf, newForm, readShopForm } from "../src/shop/shop-form.ts";
import {
  movedIds,
  priceChange,
  priceText,
  shopStats,
  stateOf,
  visibleShopItems,
} from "../src/shop/shop-list.ts";

const NOW = 1_800_000_000_000;
const HOUR = 3_600_000;

const entry = (
  id: string,
  extra: Partial<AdminShopItem["item"]> = {},
  active = true,
): AdminShopItem => ({
  item: {
    id,
    kind: "furniture",
    name: id,
    rarity: "common",
    price: 100,
    section: "furniture",
    sortOrder: 10,
    asset: { _tag: "Bundled", id },
    ...extra,
  } as AdminShopItem["item"],
  active,
  version: 2,
  createdAt: NOW - HOUR,
  createdBy: "a",
  updatedAt: NOW - HOUR,
  updatedBy: "a",
});

const onSale = entry("lamp", { sale: { price: 80, from: NOW - HOUR, until: NOW + HOUR } });
const saleOver = entry("rug", { sale: { price: 80, from: NOW - 2 * HOUR, until: NOW - HOUR } });
const hidden = entry("vase", {}, false);
const shelf = [onSale, saleOver, hidden];

describe("shop list", () => {
  it("counts an item on sale only inside its sale and only while active", () => {
    expect(shopStats(shelf, NOW)).toEqual({ items: 3, active: 2, onSale: 1 });
    expect(shelf.map((item) => stateOf(item, NOW))).toEqual(["on-sale", "active", "inactive"]);
    expect(priceText(onSale, NOW)).toBe("80 (base 100)");
    expect(priceText(saleOver, NOW)).toBe("100 (base 100)");
  });

  it("filters by state and keeps each item's shelf place while sorted by price", () => {
    const view = { query: "", state: "active", column: "price", direction: "ascending" } as const;
    expect(visibleShopItems(shelf, view, NOW).map((row) => [row.entry.item.id, row.index])).toEqual(
      [
        ["lamp", 0],
        ["rug", 1],
      ],
    );
  });

  it("swaps an item with its neighbour, and refuses to move past either end", () => {
    expect(movedIds(shelf, 1, -1)).toEqual(["rug", "lamp", "vase"]);
    expect(movedIds(shelf, 0, -1)).toBeNull();
    expect(movedIds(shelf, 2, 1)).toBeNull();
  });

  it("reads the price change from the saved snapshots", () => {
    const change = { id: 1, itemId: "x", at: 0, by: "a", action: "edit" } as const;
    expect(priceChange({ ...change, before: { price: 120 }, after: { price: 90 } })).toBe(
      "120 → 90",
    );
    expect(priceChange({ ...change, before: null, after: { price: 90 } })).toBe("— → 90");
    expect(priceChange({ ...change, before: ["a"], after: ["b"] })).toBe("— → —");
  });
});

describe("shop form", () => {
  it("reads back the item it was filled from, sale times to the millisecond", () => {
    const sale = entry("lamp", {
      sale: { price: 80, from: NOW - HOUR + 1234, until: NOW + HOUR + 5678 },
      deal: { discount: 0.25, order: 3 },
      blurb: "Warm",
      minBuild: 40,
      plus: true,
    });
    expect(readShopForm(formOf(sale, "0"), 10, sale)).toEqual(Result.succeed(sale.item));
  });

  it("starts a new item after the last one on the shelf and in the deals", () => {
    const deal = entry("fern", { deal: { discount: 0.5, order: 0 } });
    expect(newForm([deal, hidden])).toMatchObject({ dealOrder: "1", price: "100", active: true });
  });

  it("puts an item that joins the deals after the others", () => {
    const deal = entry("fern", { deal: { discount: 0.5, order: 0 } });
    const next = newForm([deal, hidden]).dealOrder;
    expect(formOf(hidden, next)).toMatchObject({ dealOn: false, dealOrder: "1" });
    expect(formOf(deal, next)).toMatchObject({ dealOn: true, dealOrder: "0" });
  });

  it("names the fields the Schema refuses, then the server's rule", () => {
    const form = { ...newForm([]), id: "Bad Id", name: "", price: "-1" };
    const read = readShopForm(form, 10, null);
    const paths = Result.isFailure(read) ? read.failure.map((problem) => problem.path) : [];
    expect(paths).toEqual(expect.arrayContaining(["id", "name", "price", "asset.id"]));

    const ink = { ...newForm([]), id: "dusk", name: "Dusk", kind: "ink", bundledId: "dusk" };
    expect(readShopForm(ink, 10, null)).toEqual(
      Result.fail([{ path: "", message: "An ink's id starts with ink-." }]),
    );
  });

  it("asks for a picture before an uploaded one can be saved", () => {
    const form = { ...formOf(onSale, "0"), source: "Picture" as const, picture: "" };
    expect(readShopForm(form, 10, onSale)).toEqual(
      Result.fail([{ path: "asset.key", message: "Upload a picture, or use a bundled one." }]),
    );
  });
});
