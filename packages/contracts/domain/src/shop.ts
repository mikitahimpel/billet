import { Schema } from "effect";
import { LocalDay } from "./coins.ts";
import type { EpochMillis } from "./ids.ts";
import { InkId } from "./inks.ts";
import { ApplianceId } from "./kitchen.ts";
import { PostageId } from "./postage.ts";
import type { PriceBook } from "./shop-catalog.ts";

const slug = Schema.String.check(
  Schema.isPattern(/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/),
  Schema.isMaxLength(40),
);

/** Never reused. */
export const RoomItemId = slug.pipe(Schema.brand("RoomItemId"));
export type RoomItemId = typeof RoomItemId.Type;

/** A bundle or a week's featured set. Never reused. */
export const PieceSetId = slug.pipe(Schema.brand("PieceSetId"));
export type PieceSetId = typeof PieceSetId.Type;

/** The app keeps its own name, art and copy for the id. */
export interface RoomItem {
  readonly id: RoomItemId;
  /** In coins. */
  readonly price: number;
}

/** Pieces sold together for `share` of the sum of the ones the pair does not own yet. */
export interface PieceSet {
  readonly id: PieceSetId;
  readonly items: ReadonlyArray<RoomItemId>;
  readonly share: number;
}

const decodeItemId = Schema.decodeSync(RoomItemId);
const decodeSetId = Schema.decodeSync(PieceSetId);

const item = (id: string, price: number): RoomItem => ({ id: decodeItemId(id), price });

const set = (id: string, items: ReadonlyArray<string>, share: number): PieceSet => ({
  id: decodeSetId(id),
  items: items.map((id) => decodeItemId(id)),
  share,
});

/** Canonical: the app mirrors it, and an id stays once sold. One partner's purchase is both
 * partners'. Prices are placeholders until the owner sets them. */
export const roomItems: ReadonlyArray<RoomItem> = [
  item("armchair", 320),
  item("lamp", 140),
  item("monstera", 90),
  item("bookcase", 260),
  item("rug", 180),
  item("yarn", 60),
  item("mouse", 45),
  item("tower", 540),
  item("print", 120),
  item("teatable", 210),
  item("donutbed", 380),
  item("lantern", 150),
];

/** Never bought and never listed as bought. */
export const starterItems: ReadonlyArray<RoomItemId> = [decodeItemId("lamp"), decodeItemId("rug")];

export const bundles: ReadonlyArray<PieceSet> = [
  set("mochi-playday", ["yarn", "mouse", "tower"], 0.7),
  set("reading-nook", ["bookcase", "armchair", "lamp"], 0.75),
  set("window-glow", ["lantern", "monstera", "print"], 0.75),
];

/** One a week in turn. */
export const featuredSets: ReadonlyArray<PieceSet> = [
  set("rainy-evening", ["lamp", "armchair", "print"], 0.5),
  set("nap-time", ["donutbed", "rug", "lamp"], 0.5),
  set("tea-for-two", ["teatable", "monstera", "lantern"], 0.5),
];

/** Spent at once, so the pair never owns a treat. */
export const treatPrice = 10;

export const roomItemOf = (id: string): RoomItem | undefined =>
  roomItems.find((entry) => entry.id === id);

export const pieceSetOf = (id: string): PieceSet | undefined =>
  [...bundles, ...featuredSets].find((entry) => entry.id === id);

export const KnownRoomItemId = RoomItemId.check(
  Schema.makeFilter((id) => roomItemOf(id) !== undefined || `expected a piece the catalog sells`),
);

export const KnownPieceSetId = PieceSetId.check(
  Schema.makeFilter((id) => pieceSetOf(id) !== undefined || `expected a set the catalog sells`),
);

const dayMillis = 86_400_000;
/** The first day of week 0. */
const firstMonday = Date.UTC(2024, 0, 1);

/** Changes on Mondays; `utcOffsetSeconds` moves the week to the couple's own midnight. */
export const featuredSetAt = (at: EpochMillis, utcOffsetSeconds = 0): PieceSet => {
  const days = Math.floor((at + utcOffsetSeconds * 1000 - firstMonday) / dayMillis);
  const week = Math.floor(Math.max(0, days) / 7);
  return featuredSets[week % featuredSets.length] as PieceSet;
};

export const soldIn = (id: string, book?: PriceBook): RoomItem | undefined => {
  if (book === undefined) return roomItemOf(id);
  const found = book.items.find((entry) => entry.id === id);
  return found === undefined ? undefined : { id: decodeItemId(found.id), price: found.price };
};

/** Halves round up, as the app's do. */
export const roundToFive = (value: number): number => Math.round(value / 5) * 5;

/** The share of the pieces not owned yet, next to their sum. Undefined once all are owned. */
export const setPrice = (
  pieces: PieceSet,
  owned: ReadonlySet<string>,
  book?: PriceBook,
): { readonly price: number; readonly sum: number } | undefined => {
  const missing = pieces.items.flatMap((id) => {
    const sold = soldIn(id, book);
    return sold === undefined || owned.has(id) ? [] : [sold];
  });
  if (missing.length === 0) return undefined;
  const sum = missing.reduce((total, piece) => total + piece.price, 0);
  return { price: roundToFive(sum * pieces.share), sum };
};

/** A `Set` buys only the set's missing pieces. */
export const ShopOffer = Schema.TaggedUnion({
  /** A kitchen appliance, unlocked for good. */
  Appliance: { appliance: ApplianceId },
  Ink: { ink: InkId },
  Item: { item: RoomItemId },
  /** A note's stamp or seal, unlocked for good. */
  Postage: { postage: PostageId },
  Set: { set: KnownPieceSetId },
  Treat: {},
});
export type ShopOffer = typeof ShopOffer.Type;

export const CollectionId = slug.pipe(Schema.brand("CollectionId"));
export type CollectionId = typeof CollectionId.Type;

export const PlacementSurface = Schema.Literals(["floor", "backWall", "leftWall"]);
export type PlacementSurface = typeof PlacementSurface.Type;

/** The rooms a piece can stand in. A placement that names none is in the living room. */
export const DecorRoom = Schema.Literals(["living", "bedroom"]);
export type DecorRoom = typeof DecorRoom.Type;

/** A grid cell of 5 cm, counted from the room's middle. */
export const Cell = Schema.Int.check(Schema.isBetween({ minimum: -9, maximum: 9 }));

/**
 * Where a piece stands. `u` runs across the floor and the back wall (x) and along the left wall (z);
 * `v` runs into the room on the floor and is 0 on a wall. A piece is owned once, so one placement
 * per item. `quarterTurns` is 0 to 3 for turns of 90 degrees; 4 to 7 add a further 45 degrees to
 * the turn of `quarterTurns - 4`, so a layout kept before fine turns reads the same. `room` is absent
 * for the living room, so a layout kept before the bedroom could be arranged reads the same.
 */
export const Placement = Schema.Struct({
  item: RoomItemId,
  surface: PlacementSurface,
  u: Cell,
  v: Cell,
  quarterTurns: Schema.Int.check(Schema.isBetween({ minimum: 0, maximum: 7 })),
  room: Schema.optionalKey(DecorRoom),
});
export type Placement = typeof Placement.Type;

/** `inks` and `items` start with the free ink and starter pieces, then purchase order.
 * `giftDay`: the local day the daily gift was last opened, absent before the first. */
export const PairShop = Schema.Struct({
  /** Signed: negative after an Apple refund of spent coins, until earning pays it down. */
  balance: Schema.Int,
  inks: Schema.Array(InkId),
  items: Schema.Array(RoomItemId),
  /** The stamps and seals the pair unlocked, in purchase order. Absent from a server before they
   * were sold, which let every one be sent. */
  postage: Schema.optionalKey(Schema.Array(PostageId)),
  /** The kitchen appliances the pair unlocked, in purchase order. Absent from a server before
   * they were sold. */
  appliances: Schema.optionalKey(Schema.Array(ApplianceId)),
  wishlist: Schema.Array(RoomItemId),
  giftDay: Schema.optionalKey(LocalDay),
  bonuses: Schema.Array(CollectionId),
  /** Where the pair stood its pieces; absent from a room that never placed one. */
  layout: Schema.optionalKey(Schema.Array(Placement)),
  /** The room's own furniture the pair put away (`base-` pieces); the rest of it stands where the room has it
   * unless `layout` moved it. Absent from a server before the furniture could be moved. */
  stowed: Schema.optionalKey(Schema.Array(RoomItemId)),
});
export type PairShop = typeof PairShop.Type;

export interface PieceCollection {
  readonly id: CollectionId;
  readonly items: ReadonlyArray<RoomItemId>;
  /** Paid once, when the pair first owns every piece. */
  readonly bonus: number;
}

const decodeCollectionId = Schema.decodeSync(CollectionId);

const collection = (id: string, items: ReadonlyArray<string>, bonus: number): PieceCollection => ({
  id: decodeCollectionId(id),
  items: items.map((id) => decodeItemId(id)),
  bonus,
});

/** Starter pieces count as owned. Bonuses are small so a collection never shortcuts earning it. */
export const collections: ReadonlyArray<PieceCollection> = [
  collection(
    "cozy-autumn",
    ["lamp", "lantern", "armchair", "rug", "teatable", "print", "monstera"],
    40,
  ),
  collection("mochis-corner", ["yarn", "mouse", "tower", "donutbed"], 25),
];

export const collectionOf = (id: string): PieceCollection | undefined =>
  collections.find((entry) => entry.id === id);

/** Given once per account, when its first room opens: a start towards a first piece, never one. */
export const welcomeCoins = 30;

/** Grams. */
export const treatGrams = 20;

// Rotations are pure in the seed (the pair id) and local day, so both phones and the server
// agree without asking. 64-bit hash and generator, as in the app's `ShopOffers`.

const mask64 = (1n << 64n) - 1n;

// The contracts run without the DOM or Node, so no `TextEncoder`.
const utf8 = (text: string): ReadonlyArray<number> =>
  [...text].flatMap((char) => {
    const code = char.codePointAt(0) ?? 0;
    if (code < 0x80) return [code];
    if (code < 0x800) return [0xc0 | (code >> 6), 0x80 | (code & 0x3f)];
    if (code < 0x10000) {
      return [0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f)];
    }
    return [
      0xf0 | (code >> 18),
      0x80 | ((code >> 12) & 0x3f),
      0x80 | ((code >> 6) & 0x3f),
      0x80 | (code & 0x3f),
    ];
  });

/** FNV-1a over the UTF-8 bytes. */
export const fnv1a = (text: string): bigint => {
  let hash = 0xcbf2_9ce4_8422_2325n;
  for (const byte of utf8(text)) {
    hash = ((hash ^ BigInt(byte)) * 0x100_0000_01b3n) & mask64;
  }
  return hash;
};

export const splitMix64 = (seed: bigint): (() => bigint) => {
  let state = seed & mask64;
  return () => {
    state = (state + 0x9e37_79b9_7f4a_7c15n) & mask64;
    let z = state;
    z = ((z ^ (z >> 30n)) * 0xbf58_476d_1ce4_e5b9n) & mask64;
    z = ((z ^ (z >> 27n)) * 0x94d0_49bb_1331_11ebn) & mask64;
    return z ^ (z >> 31n);
  };
};

/** The app's key for a day: no zero padding, such as `2026-11-5`. */
const dayKey = (day: LocalDay): string =>
  day
    .split("-")
    .map((part) => String(Number(part)))
    .join("-");

/** `discount` 0.25 is 25% off. */
export interface Deal {
  readonly item: RoomItemId;
  readonly discount: number;
  readonly price: number;
}

export const dealCount = 4;

const dealOf = (item: string, discount: number) => ({ item: decodeItemId(item), discount });

export const dealPool: ReadonlyArray<{ readonly item: RoomItemId; readonly discount: number }> = [
  dealOf("teatable", 0.25),
  dealOf("yarn", 0.3),
  dealOf("lantern", 0.2),
  dealOf("bookcase", 0.2),
  dealOf("mouse", 0.3),
  dealOf("lamp", 0.25),
  dealOf("donutbed", 0.2),
  dealOf("monstera", 0.3),
  dealOf("print", 0.25),
];

/** In the order they were drawn. */
export const dealsOn = (seed: string, day: LocalDay, book?: PriceBook): ReadonlyArray<Deal> => {
  const next = splitMix64(fnv1a(`${seed}|deals|${dayKey(day)}`));
  const pool =
    book === undefined
      ? [...dealPool]
      : book.deals.flatMap((entry) =>
          book.items.some((sold) => sold.id === entry.item)
            ? [{ item: decodeItemId(entry.item), discount: entry.discount }]
            : [],
        );
  const picked: Array<Deal> = [];
  while (picked.length < dealCount && pool.length > 0) {
    const [entry] = pool.splice(Number(next() % BigInt(pool.length)), 1);
    if (entry === undefined) break;
    const price = soldIn(entry.item, book)?.price ?? 0;
    picked.push({ ...entry, price: roundToFive(price * (1 - entry.discount)) });
  }
  return picked;
};

export const itemPriceOn = (
  item: RoomItem,
  seed: string,
  day: LocalDay,
  book?: PriceBook,
): { readonly price: number; readonly deal?: Deal } => {
  const deal = dealsOn(seed, day, book).find((entry) => entry.item === item.id);
  return deal === undefined ? { price: item.price } : { price: deal.price, deal };
};

export const GiftReward = Schema.TaggedUnion({
  Coins: { coins: Schema.Int.check(Schema.isGreaterThanOrEqualTo(0)) },
  Item: { item: RoomItemId },
});
export type GiftReward = typeof GiftReward.Type;

/** Gift coins are one of these; one day in ten it is one of `giftItems` instead. */
export const giftCoins: ReadonlyArray<number> = [1, 2];
export const giftItems: ReadonlyArray<RoomItemId> = ["mouse", "yarn", "monstera"].map((id) =>
  decodeItemId(id),
);

/** A piece the pair already owns turns into coins. */
export const giftOn = (seed: string, day: LocalDay, owned: ReadonlySet<string>): GiftReward => {
  const next = splitMix64(fnv1a(`${seed}|gift|${dayKey(day)}`));
  const roll = next();
  if (roll % 10n === 0n) {
    const item = giftItems[Number((roll / 10n) % BigInt(giftItems.length))];
    if (item !== undefined && !owned.has(item)) return { _tag: "Item", item };
  }
  return { _tag: "Coins", coins: giftCoins[Number(next() % BigInt(giftCoins.length))] ?? 0 };
};
