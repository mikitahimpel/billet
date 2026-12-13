import { Schema } from "effect";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { Limit } from "./share.ts";

export const AdminShopItem = Schema.Struct({
  item: ShopCatalogItem,
  active: Schema.Boolean,
  version: Schema.Number,
  createdAt: Schema.Number,
  createdBy: Schema.String,
  updatedAt: Schema.Number,
  updatedBy: Schema.String,
});
export type AdminShopItem = typeof AdminShopItem.Type;

export const ShopItems = Schema.Struct({ items: Schema.Array(AdminShopItem) }).annotate({
  identifier: "ShopItems",
});
export type ShopItems = typeof ShopItems.Type;

export const ShopHistoryQuery = { limit: Schema.optional(Limit(500)) };

export const ShopChange = Schema.Struct({
  id: Schema.Number,
  itemId: Schema.String,
  at: Schema.Number,
  by: Schema.String,
  action: Schema.Literals(["create", "edit", "activate", "deactivate", "reorder"]),
  /** Absent for a new item. */
  before: Schema.optional(Schema.Unknown),
  after: Schema.optional(Schema.Unknown),
});
export type ShopChange = typeof ShopChange.Type;

export const ShopHistory = Schema.Struct({
  changes: Schema.Array(ShopChange),
}).annotate({ identifier: "ShopHistory" });
export type ShopHistory = typeof ShopHistory.Type;
