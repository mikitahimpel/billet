import { Schema } from "effect";
import { InkId, freeInk, inkOf, inks } from "./inks.ts";
import { PostageId, postage, postageOf } from "./postage.ts";
import { RoomItemId, roomItemOf, roomItems, starterItems } from "./shop.ts";

/** The App Store subscription group both plans belong to. One level: the plans are the same
 * thing billed differently. */
export const plusGroup = "Ourio Plus";

export const PlusPlan = Schema.Literals(["monthly", "yearly"]);
export type PlusPlan = typeof PlusPlan.Type;

/** Canonical: the app's StoreKit configuration must match (tested in `contracts-fixtures`).
 * Prices: US tier in USD, set by the owner. `parcels` is how many parcels one paid period brings,
 * one a month. `trialDays`: the free trial StoreKit offers as the introductory offer, to an Apple
 * Account that never had one in the group; a trial period brings no parcel. */
export const plusProducts = [
  { id: "com.ourio.app.plus.monthly", plan: "monthly", price: "4.99", parcels: 1, trialDays: 0 },
  { id: "com.ourio.app.plus.yearly", plan: "yearly", price: "39.99", parcels: 12, trialDays: 7 },
] as const;

export type PlusProduct = (typeof plusProducts)[number];

export const PlusProductId = Schema.Literals([plusProducts[0].id, plusProducts[1].id]);
export type PlusProductId = typeof PlusProductId.Type;

export const plusProductOf = (productId: string): PlusProduct | undefined =>
  plusProducts.find((product) => product.id === productId);

export const plusProductFor = (plan: PlusPlan): PlusProduct =>
  plan === "monthly" ? plusProducts[0] : plusProducts[1];

/**
 * The dearest a piece a parcel may hold, in coins, inclusive. The top pieces (the donut bed at
 * 380 and the tower at 540, each four weeks or more of play) stay earned or bought, so Plus never
 * becomes the cheap way to the rarest things. See docs/subscription.md#parcels.
 */
export const parcelPriceCeiling = 320;

/** `parcel:<transactionId>` for a month, `parcel:<transactionId>:<n>` for the nth month of a
 * year. Derived from Apple's transaction, so the same paid month is the same parcel everywhere. */
export const ParcelId = Schema.String.check(
  Schema.isPattern(/^parcel:[A-Za-z0-9._-]{1,80}(:([1-9]|1[0-2]))?$/),
).pipe(Schema.brand("ParcelId"));
export type ParcelId = typeof ParcelId.Type;

/**
 * The Plus collection: pieces only a parcel brings, never sold for coins. One parcel holds one
 * piece; a piece made in several colours is one entry, and the pair picks the colour as they open
 * it. No release schedule is promised: pieces join when they are made. `value` is the coin price
 * a refund of the parcel's month owes, as for a Shop piece; it is never a sale price.
 */
export const plusCollection = [
  { piece: "beanbag", colours: ["beanbag", "beanbag-sage", "beanbag-terracotta"], value: 260 },
  { piece: "floorcushion", colours: ["floorcushion-sage", "floorcushion-terracotta"], value: 120 },
  { piece: "recordplayer", colours: ["recordplayer"], value: 280 },
  { piece: "fishtank", colours: ["fishtank"], value: 300 },
  { piece: "globe", colours: ["globe"], value: 160 },
  { piece: "guitar", colours: ["guitar"], value: 300 },
] as const;

const collectionValueOf = (item: string): number | undefined =>
  plusCollection.find((entry) => (entry.colours as ReadonlyArray<string>).includes(item))?.value;

/** Every room item id the collection holds, each colour its own id. */
export const plusCollectionItems: ReadonlyArray<RoomItemId> = plusCollection.flatMap((entry) =>
  entry.colours.map((id) => Schema.decodeSync(RoomItemId)(id)),
);

/** What a parcel may become: one room piece, ink, stamp or seal. Never a set or a treat. */
export const ParcelOffer = Schema.TaggedUnion({
  Ink: { ink: InkId },
  Item: { item: RoomItemId },
  Postage: { postage: PostageId },
});
export type ParcelOffer = typeof ParcelOffer.Type;

/** The coin price the shop sells it for, or a collection piece's value; undefined when a parcel
 * cannot hold it. */
export const priceOfParcelOffer = (offer: ParcelOffer): number | undefined => {
  switch (offer._tag) {
    case "Ink":
      return offer.ink === freeInk ? undefined : inkOf(offer.ink)?.price;
    case "Item":
      if (starterItems.includes(offer.item)) return undefined;
      return roomItemOf(offer.item)?.price ?? collectionValueOf(offer.item);
    case "Postage":
      return postageOf(offer.postage)?.price;
  }
};

const isCollectionPiece = (offer: ParcelOffer): boolean =>
  offer._tag === "Item" && plusCollectionItems.includes(offer.item);

/** A Shop piece up to the ceiling, or any piece of the collection. */
export const fitsParcel = (offer: ParcelOffer): boolean => {
  const price = priceOfParcelOffer(offer);
  if (price === undefined) return false;
  return isCollectionPiece(offer) || price <= parcelPriceCeiling;
};

/** Everything a parcel may hold, whether the pair owns it or not: each colour of a collection
 * piece is its own choice. */
export const parcelChoices: ReadonlyArray<ParcelOffer> = [
  ...plusCollectionItems.map((item) => ParcelOffer.cases.Item.make({ item })),
  ...roomItems.map((item) => ParcelOffer.cases.Item.make({ item: item.id })),
  ...inks.map((ink) => ParcelOffer.cases.Ink.make({ ink: ink.id })),
  ...postage.map((entry) => ParcelOffer.cases.Postage.make({ postage: entry.id })),
].filter(fitsParcel);
