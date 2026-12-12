import { Query } from "@effect/ui";
import { Conflict, Exists } from "@billet/contracts-admin-api/errors";

import { AdminShopItem, ShopChange } from "@billet/contracts-admin-api/shop";
import type { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

/** As many changes as an item's page reads. */
const HISTORY_LIMIT = 500;

export const ShopTag = Query.Tag("shop");

export class ListShopItems extends Query.Service<ListShopItems>()("admin/ListShopItems", {
  success: Schema.Array(AdminShopItem),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [ShopTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () =>
        read.shop.items().pipe(
          Effect.map(({ items }) => items),
          asAdminApiError,
        );
    }),
  );
}

export class ShopHistory extends Query.Service<ShopHistory>()("admin/ShopHistory", {
  success: Schema.Array(ShopChange),
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [ShopTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () =>
        read.shop.history({ query: { limit: HISTORY_LIMIT } }).pipe(
          Effect.map(({ changes }) => changes),
          asAdminApiError,
        );
    }),
  );
}

export type ShopSaveOutcome =
  | { readonly _tag: "Saved"; readonly saved: AdminShopItem }
  | { readonly _tag: "Conflict" }
  | { readonly _tag: "Exists" }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

const saveFailure = (error: unknown): ShopSaveOutcome => {
  if (error instanceof Exists) return { _tag: "Exists" };
  if (error instanceof Conflict) return { _tag: "Conflict" };
  const refusal = refusalOf(error);
  if (refusal !== undefined) return { _tag: "Refused", message: refusal };
  return { _tag: "Failed", status: statusOf(error) };
};

const saved = (item: AdminShopItem): ShopSaveOutcome => ({ _tag: "Saved", saved: item });

/** An id that was ever used is `Exists`. */
export const createShopItem = (
  item: ShopCatalogItem,
  active: boolean,
): Effect.Effect<ShopSaveOutcome, never, AdminClient> =>
  Effect.flatMap(AdminClient, ({ panel }) =>
    panel.shopWrites.createItem({ payload: { item, active } }),
  ).pipe(
    Effect.map(saved),
    Effect.catch((error) => Effect.succeed(saveFailure(error))),
  );

/** Against the version the form read. */
export const saveShopItem = (
  item: ShopCatalogItem,
  active: boolean,
  expectedVersion: number,
): Effect.Effect<ShopSaveOutcome, never, AdminClient> =>
  Effect.flatMap(AdminClient, ({ panel }) =>
    panel.shopWrites.saveItem({
      params: { id: item.id },
      payload: { item, active, expectedVersion },
    }),
  ).pipe(
    Effect.map(saved),
    Effect.catch((error) => Effect.succeed(saveFailure(error))),
  );

export type OrderOutcome =
  | { readonly _tag: "Done" }
  | { readonly _tag: "Failed"; readonly status: number };

/** The listed ids get sort orders 10, 20, … in this order. */
export const putShopOrder = (
  ids: ReadonlyArray<string>,
): Effect.Effect<OrderOutcome, never, AdminClient> =>
  Effect.flatMap(AdminClient, ({ panel }) => panel.shopWrites.order({ payload: { ids } })).pipe(
    Effect.as<OrderOutcome>({ _tag: "Done" }),
    Effect.catch((error) =>
      Effect.succeed<OrderOutcome>({ _tag: "Failed", status: statusOf(error) }),
    ),
  );

export type UploadOutcome =
  | { readonly _tag: "Uploaded"; readonly key: string }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

/** The server checks the bytes and names the picture by a hash of them. */
export const uploadShopArt = (
  bytes: Uint8Array,
): Effect.Effect<UploadOutcome, never, AdminClient> =>
  Effect.flatMap(AdminClient, ({ panel }) => panel.shopWrites.uploadArt({ payload: bytes })).pipe(
    Effect.map(({ key }): UploadOutcome => ({ _tag: "Uploaded", key })),
    Effect.catch((error) => {
      const refusal = refusalOf(error);
      return Effect.succeed<UploadOutcome>(
        refusal === undefined
          ? { _tag: "Failed", status: statusOf(error) }
          : { _tag: "Refused", message: refusal },
      );
    }),
  );

/** Where the app, and this panel, read an uploaded picture. */
export const shopArtUrl = (key: string) => `/v1/shop/art/${key}`;
