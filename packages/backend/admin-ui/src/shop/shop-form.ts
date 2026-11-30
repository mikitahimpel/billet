import { shopItemProblem } from "@billet/backend-shop/shop-validate";
import { ShopCatalogItem, ShopRarity } from "@billet/contracts-domain/shop-catalog";
import { Result, Schema, SchemaParser } from "effect";
import { fromLocalInput, toLocalInput } from "../maintenance/status-form.ts";
import { type Problem, problemsOf } from "../ui/schema-problems.ts";
import type { AdminShopItem } from "./shop-api.ts";

export const RARITIES: ReadonlyArray<ShopRarity> = ["common", "rare", "epic", "legendary"];
/** Suggestions only: the kind and the shelf are open, and the app skips ones it doesn't know. */
export const SHOP_KINDS = ["furniture", "decor", "mochi", "room", "ink", "coat", "accessory"];
export const SHOP_SECTIONS = ["furniture", "decor", "mochi", "room", "inks"];

export const AssetSource = Schema.Literals(["Bundled", "Picture"]);
export type AssetSource = typeof AssetSource.Type;

/** The item form as typed: numbers and times as the inputs hold them, read on submit. */
export const ShopItemForm = Schema.Struct({
  id: Schema.String,
  name: Schema.String,
  blurb: Schema.String,
  kind: Schema.String,
  section: Schema.String,
  rarity: ShopRarity,
  mood: Schema.String,
  plus: Schema.Boolean,
  isNew: Schema.Boolean,
  minBuild: Schema.String,
  source: AssetSource,
  bundledId: Schema.String,
  /** The uploaded picture's key, or "" before one is uploaded. */
  picture: Schema.String,
  price: Schema.String,
  saleOn: Schema.Boolean,
  salePrice: Schema.String,
  /** `datetime-local` values in the reader's zone. */
  saleFrom: Schema.String,
  saleUntil: Schema.String,
  dealOn: Schema.Boolean,
  /** Whole percent off, 1 to 99. */
  dealPercent: Schema.String,
  dealOrder: Schema.String,
  active: Schema.Boolean,
});
export type ShopItemForm = typeof ShopItemForm.Type;

const NEW_PRICE = 100;
const NEW_DEAL_PERCENT = 25;
/** Sort orders step by ten, as `PUT /shop-order` writes them, so an item fits between two. */
const SORT_STEP = 10;

const msToLocal = (ms: number | undefined) =>
  ms === undefined ? "" : toLocalInput(new Date(ms).toISOString());

const msFromLocal = (value: string): number | undefined => {
  const iso = fromLocalInput(value);
  return iso === undefined ? undefined : Date.parse(iso);
};

/** A blank number field is absent; anything else is read as typed and checked by the Schema. */
const numberOf = (value: string): number | undefined =>
  value.trim() === "" ? undefined : Number(value);

/** `nextDealOrder` is where the item joins the deals if they are turned on: after the others. */
export const formOf = (entry: AdminShopItem, nextDealOrder: string): ShopItemForm => {
  const { item } = entry;
  const picture = item.asset._tag === "Picture" ? item.asset.key : "";
  return {
    id: item.id,
    name: item.name,
    blurb: item.blurb ?? "",
    kind: item.kind,
    section: item.section,
    rarity: item.rarity,
    mood: item.mood ?? "",
    plus: item.plus === true,
    isNew: item.isNew === true,
    minBuild: item.minBuild === undefined ? "" : String(item.minBuild),
    source: item.asset._tag,
    bundledId: item.asset._tag === "Bundled" ? item.asset.id : "",
    picture,
    price: String(item.price),
    saleOn: item.sale !== undefined,
    salePrice: item.sale === undefined ? "" : String(item.sale.price),
    saleFrom: msToLocal(item.sale?.from),
    saleUntil: msToLocal(item.sale?.until),
    dealOn: item.deal !== undefined,
    dealPercent: String(
      item.deal === undefined ? NEW_DEAL_PERCENT : Math.round(item.deal.discount * 100),
    ),
    dealOrder: item.deal === undefined ? nextDealOrder : String(item.deal.order),
    active: entry.active,
  };
};

/** The form for a new item, with the old panel's defaults: last on the shelf, last in the deals. */
export const newForm = (items: ReadonlyArray<AdminShopItem>): ShopItemForm => ({
  id: "",
  name: "",
  blurb: "",
  kind: "furniture",
  section: "furniture",
  rarity: "common",
  mood: "",
  plus: false,
  isNew: false,
  minBuild: "",
  source: "Bundled",
  bundledId: "",
  picture: "",
  price: String(NEW_PRICE),
  saleOn: false,
  salePrice: "",
  saleFrom: "",
  saleUntil: "",
  dealOn: false,
  dealPercent: String(NEW_DEAL_PERCENT),
  dealOrder: String(items.filter((entry) => entry.item.deal !== undefined).length),
  active: true,
});

export const newSortOrder = (items: ReadonlyArray<AdminShopItem>) => (items.length + 1) * SORT_STEP;

/** A sale time left as shown keeps the saved instant to the millisecond, not the minute shown. */
const saleTime = (value: string, saved: number | undefined) =>
  value === msToLocal(saved) ? saved : msFromLocal(value);

/** The item the form describes, before it is checked. */
export const draftOf = (
  form: ShopItemForm,
  sortOrder: number,
  saved: AdminShopItem | null,
): unknown => {
  const blurb = form.blurb.trim();
  const mood = form.mood.trim();
  const minBuild = numberOf(form.minBuild);
  const savedSale = saved?.item.sale;
  const dealPercent = numberOf(form.dealPercent);
  return {
    id: form.id.trim(),
    kind: form.kind.trim(),
    name: form.name.trim(),
    rarity: form.rarity,
    price: numberOf(form.price),
    section: form.section.trim(),
    sortOrder,
    asset:
      form.source === "Picture"
        ? { _tag: "Picture", key: form.picture }
        : { _tag: "Bundled", id: form.bundledId.trim() },
    ...(blurb === "" ? {} : { blurb }),
    ...(mood === "" ? {} : { mood }),
    ...(form.plus ? { plus: true } : {}),
    ...(form.isNew ? { isNew: true } : {}),
    ...(minBuild === undefined ? {} : { minBuild }),
    ...(form.saleOn
      ? {
          sale: {
            price: numberOf(form.salePrice),
            from: saleTime(form.saleFrom, savedSale?.from),
            until: saleTime(form.saleUntil, savedSale?.until),
          },
        }
      : {}),
    ...(form.dealOn
      ? {
          deal: {
            discount: dealPercent === undefined ? undefined : dealPercent / 100,
            order: numberOf(form.dealOrder),
          },
        }
      : {}),
  };
};

const decode = SchemaParser.decodeUnknownResult(ShopCatalogItem);

/** The form as a catalog entry, or one problem per field at the Schema's paths, then the rule
 * the server checks beyond the shape (`shopItemProblem`) with an empty path. */
export const readShopForm = (
  form: ShopItemForm,
  sortOrder: number,
  saved: AdminShopItem | null,
): Result.Result<ShopCatalogItem, ReadonlyArray<Problem>> => {
  if (form.source === "Picture" && form.picture === "") {
    return Result.fail([{ path: "asset.key", message: "Upload a picture, or use a bundled one." }]);
  }
  const decoded = Result.mapError(
    decode(draftOf(form, sortOrder, saved), { errors: "all" }),
    problemsOf,
  );
  if (Result.isFailure(decoded)) return decoded;
  const rule = shopItemProblem(decoded.success);
  return rule === undefined ? decoded : Result.fail([{ path: "", message: rule }]);
};
