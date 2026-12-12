import { Query } from "@effect/ui";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { Effect, Option, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, dropNulls, getJson, putJson } from "../ui/admin-http.ts";

/** One row of `GET /admin/api/shop-items`: the catalog entry, its state and who last saved it. */
export const AdminShopItem = Schema.Struct({
  item: ShopCatalogItem,
  active: Schema.Boolean,
  version: Schema.Int,
  createdAt: Schema.Number,
  createdBy: Schema.String,
  updatedAt: Schema.Number,
  updatedBy: Schema.String,
});
export type AdminShopItem = typeof AdminShopItem.Type;

/** One save in `GET /admin/api/shop-history`. `before` and `after` are the item with its
 * `active` flag, or the ids in order for a `reorder` (whose `itemId` is `*`). */
export const ShopChange = Schema.Struct({
  id: Schema.Number,
  itemId: Schema.String,
  at: Schema.Number,
  by: Schema.String,
  action: Schema.String,
  before: Schema.Unknown,
  after: Schema.Unknown,
});
export type ShopChange = typeof ShopChange.Type;

const ItemList = Schema.Struct({ items: Schema.Array(AdminShopItem) });
const ChangeList = Schema.Struct({ changes: Schema.Array(ShopChange) });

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
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, "/admin/api/shop-items", ItemList, { nullsAsAbsent: true }).pipe(
          Effect.map(({ items }) => items),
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
      const client = yield* HttpClient.HttpClient;
      return () =>
        getJson(client, `/admin/api/shop-history?limit=${HISTORY_LIMIT}`, ChangeList).pipe(
          Effect.map(({ changes }) => changes),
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

/** The contract's errors: `Exists`, `Conflict`, `Refused`, `TooLarge`, each by its tag. */
const ErrorBody = Schema.Struct({
  _tag: Schema.String,
  message: Schema.optional(Schema.String),
});

const HTTP_CONFLICT = 409;
const HTTP_INVALID = 400;
const HTTP_TOO_LARGE = 413;

const errorBodyOf = (response: HttpClientResponse.HttpClientResponse) =>
  HttpClientResponse.schemaBodyJson(ErrorBody)(response).pipe(Effect.option);

const saveOutcomeOf = (response: HttpClientResponse.HttpClientResponse) =>
  Effect.gen(function* () {
    if (response.status === 200 || response.status === 201) {
      const body = yield* response.json;
      const saved = yield* Schema.decodeUnknownEffect(AdminShopItem)(dropNulls(body));
      return { _tag: "Saved", saved } as const;
    }
    const body = yield* errorBodyOf(response);
    const error = Option.map(body, (b) => b._tag);
    if (response.status === HTTP_CONFLICT) {
      return Option.contains(error, "Exists")
        ? ({ _tag: "Exists" } as const)
        : ({ _tag: "Conflict" } as const);
    }
    if (response.status === HTTP_INVALID) {
      const message = Option.flatMapNullishOr(body, (b) => b.message);
      return {
        _tag: "Refused",
        message: Option.getOrElse(message, () => "The server rejected this item."),
      } as const;
    }
    return { _tag: "Failed", status: response.status } as const;
  });

const networkFailure = (): ShopSaveOutcome => ({ _tag: "Failed", status: 0 });

/** `POST /admin/api/shop-items`; an id that was ever used is `Exists`. */
export const createShopItem = (
  client: HttpClient.HttpClient,
  item: ShopCatalogItem,
  active: boolean,
): Effect.Effect<ShopSaveOutcome> =>
  HttpClientRequest.post("/admin/api/shop-items").pipe(
    HttpClientRequest.bodyJson({ item, active }),
    Effect.flatMap((request) => client.execute(request)),
    Effect.flatMap(saveOutcomeOf),
    Effect.orElseSucceed(networkFailure),
  );

/** `PUT /admin/api/shop-items/:id` against the version the form read. */
export const saveShopItem = (
  client: HttpClient.HttpClient,
  item: ShopCatalogItem,
  active: boolean,
  expectedVersion: number,
): Effect.Effect<ShopSaveOutcome> =>
  putJson(client, `/admin/api/shop-items/${encodeURIComponent(item.id)}`, {
    item,
    active,
    expectedVersion,
  }).pipe(Effect.flatMap(saveOutcomeOf), Effect.orElseSucceed(networkFailure));

export type OrderOutcome =
  | { readonly _tag: "Done" }
  | { readonly _tag: "Failed"; readonly status: number };

/** `PUT /admin/api/shop-order`: the listed ids get sort orders 10, 20, … in this order. */
export const putShopOrder = (
  client: HttpClient.HttpClient,
  ids: ReadonlyArray<string>,
): Effect.Effect<OrderOutcome> =>
  putJson(client, "/admin/api/shop-order", { ids }).pipe(
    Effect.map((response): OrderOutcome =>
      response.status === 200 ? { _tag: "Done" } : { _tag: "Failed", status: response.status },
    ),
    Effect.orElseSucceed((): OrderOutcome => ({ _tag: "Failed", status: 0 })),
  );

export type UploadOutcome =
  | { readonly _tag: "Uploaded"; readonly key: string }
  | { readonly _tag: "Refused"; readonly message: string }
  | { readonly _tag: "Failed"; readonly status: number };

const Uploaded = Schema.Struct({ key: Schema.String });

/** `POST /admin/api/shop-art` with a picture's bytes; the server names it by a hash of them. */
export const uploadShopArt = (
  client: HttpClient.HttpClient,
  bytes: Uint8Array,
  contentType: string,
): Effect.Effect<UploadOutcome> =>
  Effect.gen(function* () {
    const request = HttpClientRequest.post("/admin/api/shop-art").pipe(
      HttpClientRequest.bodyUint8Array(bytes, contentType),
    );
    const response = yield* client.execute(request);
    if (response.status === 201) {
      const { key } = yield* HttpClientResponse.schemaBodyJson(Uploaded)(response);
      return { _tag: "Uploaded", key } as const;
    }
    if (response.status === HTTP_INVALID || response.status === HTTP_TOO_LARGE) {
      const body = yield* errorBodyOf(response);
      const message = Option.flatMapNullishOr(body, (b) => b.message);
      return {
        _tag: "Refused",
        message: Option.getOrElse(message, () => "Send a WebP, PNG or JPEG of at most 1 MiB."),
      } as const;
    }
    return { _tag: "Failed", status: response.status } as const;
  }).pipe(Effect.orElseSucceed((): UploadOutcome => ({ _tag: "Failed", status: 0 })));

/** Where the app, and this panel, read an uploaded picture. */
export const shopArtUrl = (key: string) => `/v1/shop/art/${key}`;
