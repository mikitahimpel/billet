import { Clock, Context, Effect, Layer, Option, Schema } from "effect";
import { SecureRandom } from "effect/crypto";
import { MediaKey, type UserId } from "@billet/contracts-domain/ids";
import type { CompactStrokes } from "@billet/contracts-domain/ink";
import type { Note } from "@billet/contracts-domain/note";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { ParcelOffer } from "@billet/contracts-domain/plus";
import type { CoinEntry, CoinEntryId } from "@billet/contracts-domain/coins";
import { type GiftReward, RoomItemId } from "@billet/contracts-domain/shop";
import type {
  BuyRequest,
  BuyResponse,
  CoinsResponse,
  EarnRequest,
  EarnResponse,
} from "@billet/contracts-http-api/coins";
import type { InksResponse } from "@billet/contracts-http-api/inks";
import type {
  ClaimBonusRequest,
  ClaimBonusResponse,
  OpenGiftRequest,
  OpenGiftResponse,
  OrderRequest,
  OrderResponse,
  ShopResponse,
  WishRequest,
  LayoutResponse,
} from "@billet/contracts-http-api/shop";
import type { NoteEntry, SendNoteRequest } from "@billet/contracts-http-api/note";
import { freeInk, type InkId, inks as inkCatalog } from "@billet/contracts-domain/inks";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import type { RoomDecision, RoomRejection } from "@billet/backend-pair-room/room-decision";
import type { PurchaseCredit } from "@billet/backend-pair-room/room-service";
import { shopOf } from "@billet/backend-pair-room/shop-view";
import type { LayoutRequest } from "@billet/contracts-domain/decor";
import { detectImageType, extensionOf } from "./image-type.ts";
import { MediaStore, mediaPrefix } from "./media-store.ts";
import {
  AlreadyOwned,
  BonusTaken,
  CatNotAdopted,
  CollectionIncomplete,
  GiftTaken,
  LayoutRefused,
  InkNotOwned,
  PostageNotOwned,
  InvalidNote,
  NotEnoughCoins,
  NotesNotFound,
  PriceChanged,
  NotesUnavailable,
  PlusNeeded,
} from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";
import { priceBookOf } from "@billet/backend-shop/price-book";
import { ShopStore } from "@billet/backend-shop/shop-store";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { applianceNeedsPlus, type PlayPass } from "@billet/backend-pair-room/play";
import type { ShopOffer } from "@billet/contracts-domain/shop";

/** The most a compact rendition may take as JSON, matching the iOS encoder's budget. */
export const compactBudget = 3072;

const encoder = new TextEncoder();

export const compactFits = (compact: CompactStrokes) =>
  encoder.encode(JSON.stringify(compact)).length <= compactBudget;

const decodeMediaKey = Schema.decodeSync(MediaKey);

export const belongsTo = (pairId: PairId, key: MediaKey) => key.startsWith(mediaPrefix(pairId));

const decodeItemId = Schema.decodeSync(RoomItemId);

const isNotOpen = (decision: RoomDecision) =>
  decision._tag === "Rejected" && decision.rejection._tag === "RoomNotOpen";

/** An offer that is part of Ourio Plus: only its order needs the buyer's pass. */
const isPlusOffer = (offer: ShopOffer): boolean =>
  offer._tag === "Appliance" && applianceNeedsPlus(offer.appliance, "metered");

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/** Every method starts from the caller's pair in D1, never from one the client names. */
export class NotesService extends Context.Service<
  NotesService,
  {
    /** The new key ends in the extension of the format the bytes' signature declares. */
    readonly uploadImage: (
      userId: UserId,
      bytes: Uint8Array,
    ) => Effect.Effect<MediaKey, NotesNotFound | InvalidNote | NotesUnavailable>;
    readonly readImage: (
      userId: UserId,
      key: MediaKey,
    ) => Effect.Effect<Uint8Array, NotesNotFound | NotesUnavailable>;
    /** Appends a note to the room. Its image must already be in the couple's prefix. */
    readonly sendNote: (
      userId: UserId,
      request: SendNoteRequest,
    ) => Effect.Effect<
      Note,
      NotesNotFound | InvalidNote | InkNotOwned | PostageNotOwned | NotesUnavailable
    >;
    /** Every ink the shop sells, and the ones the caller's pair owns: the free ink first. */
    readonly inks: (
      userId: UserId,
    ) => Effect.Effect<InksResponse, NotesNotFound | NotesUnavailable>;
    /** The pair's coin balance and its wallet entries after `after`, oldest first. */
    readonly coins: (
      userId: UserId,
      after: CoinEntryId | undefined,
      limit: number,
    ) => Effect.Effect<CoinsResponse, NotesNotFound | NotesUnavailable>;
    /** Buys one ink with the pair's coins. A retried `id` answers with the first buy. */
    readonly buy: (
      userId: UserId,
      request: BuyRequest,
    ) => Effect.Effect<
      BuyResponse,
      NotesNotFound | NotEnoughCoins | PriceChanged | AlreadyOwned | NotesUnavailable
    >;
    readonly shop: (
      userId: UserId,
    ) => Effect.Effect<ShopResponse, NotesNotFound | NotesUnavailable>;
    /**
     * Buys one offer with the pair's coins. A retried `id` answers with the first order. `passFor`
     * is asked only for a Plus appliance; without it nothing is locked.
     */
    readonly order: (
      userId: UserId,
      request: OrderRequest,
      passFor?: (pairId: PairId) => Effect.Effect<PlayPass, NotesUnavailable>,
    ) => Effect.Effect<
      OrderResponse,
      | NotesNotFound
      | NotEnoughCoins
      | PriceChanged
      | AlreadyOwned
      | CatNotAdopted
      | PlusNeeded
      | NotesUnavailable
    >;
    /** Opens the day's gift. The partner's open, or a retry, answers with the first. */
    readonly openGift: (
      userId: UserId,
      request: OpenGiftRequest,
    ) => Effect.Effect<OpenGiftResponse, NotesNotFound | GiftTaken | NotesUnavailable>;
    /** Collects a complete collection's bonus. Asking again answers with the bonus paid. */
    readonly claimBonus: (
      userId: UserId,
      request: ClaimBonusRequest,
    ) => Effect.Effect<
      ClaimBonusResponse,
      NotesNotFound | CollectionIncomplete | BonusTaken | NotesUnavailable
    >;
    /** Pays an app earn once per ref, within the day's cap. */
    readonly earn: (
      userId: UserId,
      request: EarnRequest,
    ) => Effect.Effect<EarnResponse, NotesNotFound | NotesUnavailable>;
    /** Stands a piece, moves it or puts it back. The same id again answers `duplicate`. */
    readonly changeLayout: (
      userId: UserId,
      request: LayoutRequest,
    ) => Effect.Effect<LayoutResponse, NotesNotFound | LayoutRefused | NotesUnavailable>;
    readonly setWish: (
      userId: UserId,
      request: WishRequest,
    ) => Effect.Effect<ShopResponse, NotesNotFound | NotesUnavailable>;
    /** The balance of a pair's wallet. Payments asks by pair, never by caller. */
    readonly walletBalance: (
      pairId: PairId,
    ) => Effect.Effect<number, NotesNotFound | NotesUnavailable>;
    /** Once per entry id; answers the new balance and the coins moved, as a positive number. */
    readonly creditPurchase: (
      pairId: PairId,
      credit: PurchaseCredit,
    ) => Effect.Effect<
      { readonly balance: number; readonly coins: number },
      NotesNotFound | NotesUnavailable
    >;
    /** What a pair owns, asked by pair, as payments does for a parcel. */
    readonly pairShop: (
      pairId: PairId,
    ) => Effect.Effect<ShopResponse, NotesNotFound | NotesUnavailable>;
    /** Gives the pair one piece for no coins, as a Plus parcel does. Safe to repeat. */
    readonly grantPiece: (
      pairId: PairId,
      piece: ParcelOffer,
    ) => Effect.Effect<ShopResponse, NotesNotFound | NotesUnavailable>;
    readonly history: (
      userId: UserId,
      afterSeq: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<NoteEntry>, NotesNotFound | NotesUnavailable>;
  }
>()("@billet/backend-notes/NotesService") {
  static readonly layer: Layer.Layer<
    NotesService,
    never,
    PairingRepository | MediaStore | PairRooms | Metrics | ShopStore | SecureRandom.SecureRandom
  > = Layer.effect(
    NotesService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const media = yield* MediaStore;
      const rooms = yield* PairRooms;
      const shopStore = yield* ShopStore;
      const metrics = yield* Metrics;
      const random = yield* SecureRandom.SecureRandom;

      const pairOf = (userId: UserId) =>
        pairing.findPair(userId).pipe(
          Effect.mapError(directoryUnavailable),
          Effect.flatMap(
            Option.match({
              onNone: () => Effect.fail(new NotesNotFound()),
              onSome: (pairId) => Effect.as(annotateRefs({ pair: pairId }), pairId),
            }),
          ),
        );

      // Pairing commits in D1 and never reaches the room, so a couple's first note opens it. Two
      // first notes at once both open it, and a repeated open is accepted.
      const openRoom = Effect.fn("NotesService.openRoom")(function* (pairId: PairId) {
        const members = yield* pairing
          .findMembers(pairId)
          .pipe(Effect.mapError(directoryUnavailable));
        const [first, second] = members;
        if (first === undefined || second === undefined) {
          return yield* Effect.fail(new NotesNotFound());
        }
        yield* rooms.open(pairId, [first, second]);
      });

      const uploadImage = Effect.fn("NotesService.uploadImage")(function* (
        userId: UserId,
        bytes: Uint8Array,
      ): Effect.fn.Return<MediaKey, NotesNotFound | InvalidNote | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const type = detectImageType(bytes);
        if (type === undefined) return yield* Effect.fail(new InvalidNote());
        const id = yield* random.uuidV4();
        const key = decodeMediaKey(`${mediaPrefix(pairId)}notes/${id}.${extensionOf(type)}`);
        yield* media.put(key, bytes, userId);
        return key;
      });

      const readImage = Effect.fn("NotesService.readImage")(function* (
        userId: UserId,
        key: MediaKey,
      ): Effect.fn.Return<Uint8Array, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        if (!belongsTo(pairId, key)) return yield* Effect.fail(new NotesNotFound());
        const image = yield* media.get(key);
        return yield* Option.match(image, {
          onNone: () => Effect.fail(new NotesNotFound()),
          onSome: (bytes) => Effect.succeed(bytes),
        });
      });

      const sendNote = Effect.fn("NotesService.sendNote")(function* (
        userId: UserId,
        request: SendNoteRequest,
      ): Effect.fn.Return<
        Note,
        NotesNotFound | InvalidNote | InkNotOwned | PostageNotOwned | NotesUnavailable
      > {
        const pairId = yield* pairOf(userId);
        if (request._tag === "Drawing" && !compactFits(request.compact)) {
          return yield* Effect.fail(new InvalidNote());
        }
        // A text note carries its words; drawings and photos point at an image already uploaded.
        if (
          request._tag !== "Text" &&
          (!belongsTo(pairId, request.image) || !(yield* media.has(request.image)))
        ) {
          return yield* Effect.fail(new NotesNotFound());
        }

        const attempt = yield* rooms.sendNote(pairId, userId, request);
        const decision = isNotOpen(attempt)
          ? yield* openRoom(pairId).pipe(Effect.andThen(rooms.sendNote(pairId, userId, request)))
          : attempt;

        switch (decision._tag) {
          case "Accepted": {
            for (const output of decision.outputs) {
              // A repeated send is the same note: it is counted once, when it was stored.
              if (output._tag === "NoteAppended") {
                yield* metrics.record({ userId, pairId, name: "NoteSent" });
                return output.entry.note;
              }
              if (output._tag === "NoteRepeated") return output.entry.note;
            }
            return yield* Effect.fail(new NotesUnavailable({ reason: "note-not-appended" }));
          }
          case "Rejected":
            switch (decision.rejection._tag) {
              case "InkNotOwned":
                return yield* Effect.fail(new InkNotOwned({ ink: decision.rejection.ink }));
              case "PostageNotOwned":
                return yield* Effect.fail(
                  new PostageNotOwned({ postage: decision.rejection.postage }),
                );
              default:
                return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-note" }));
            }
        }
      });

      const history = Effect.fn("NotesService.history")(function* (
        userId: UserId,
        afterSeq: number,
        limit: number,
      ): Effect.fn.Return<ReadonlyArray<NoteEntry>, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        return yield* rooms.notesAfter(pairId, afterSeq, limit);
      });

      const owned = (bought: ReadonlyArray<InkId>) => [
        freeInk,
        ...bought.filter((ink) => ink !== freeInk),
      ];

      const inks = Effect.fn("NotesService.inks")(function* (
        userId: UserId,
      ): Effect.fn.Return<InksResponse, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const bought = yield* rooms.inks(pairId);
        return { inks: inkCatalog, owned: owned(bought) };
      });

      const coins = Effect.fn("NotesService.coins")(function* (
        userId: UserId,
        after: CoinEntryId | undefined,
        limit: number,
      ): Effect.fn.Return<CoinsResponse, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        return yield* openedRead(pairId, () => rooms.coins(pairId, after, limit));
      });

      // The room prices a buy from the catalog as it is now; the client's price only caps it.
      const termsOf = (expectedPrice: number | undefined) =>
        Effect.gen(function* () {
          const items = yield* shopStore.active.pipe(
            Effect.mapError((cause) => new NotesUnavailable({ reason: "shop-unavailable", cause })),
          );
          const at = yield* Clock.currentTimeMillis;
          return {
            book: priceBookOf(items, at),
            ...(expectedPrice === undefined ? {} : { expectedPrice }),
          };
        });

      const refusedSpend = (rejection: RoomRejection) => {
        switch (rejection._tag) {
          case "NotEnoughCoins":
            return new NotEnoughCoins({ needed: rejection.needed, have: rejection.have });
          case "AlreadyOwned":
            return new AlreadyOwned({ itemId: rejection.ink });
          case "OfferOwned":
            return new AlreadyOwned({ itemId: rejection.offer });
          case "PriceChanged":
            return new PriceChanged({ price: rejection.price });
          case "NotSold":
          case "NotOffered":
            return new NotesNotFound();
          case "CatNotAdopted":
            return new CatNotAdopted();
          case "RoomNotOpen":
          case "NotAMember":
          case "DuplicateMember":
          case "RoomAlreadyOpen":
          case "CatEntryIdTaken":
          case "InkNotOwned":
          case "PostageNotOwned":
          case "NoteNotFound":
          case "OwnNote":
          case "NotReactable":
          case "NoReaction":
          // The service answers a repeat with the first entry before the room decides.
          case "GiftTaken":
          case "BonusTaken":
          case "ListNotFound":
          case "ListItemNotFound":
          case "CollectionIncomplete":
          case "LayoutRefused":
          case "MoodNoteTooLong":
          case "RoomJournalsGame":
          case "StreakNotRestorable":
          // Only an order asks the room with a pass, and it answers this one before here.
          case "NeedsPlus":
            return new NotesUnavailable({ reason: "room-refused-buy" });
        }
      };

      // Reading a pair's shop or wallet opens its room, so welcome coins show on the first read.
      const openedRead = <A>(
        pairId: PairId,
        read: () => Effect.Effect<A | null, NotesUnavailable>,
      ): Effect.Effect<A, NotesNotFound | NotesUnavailable> =>
        Effect.gen(function* () {
          const first = yield* read();
          if (first !== null) return first;
          yield* openRoom(pairId);
          const opened = yield* read();
          return opened ?? (yield* Effect.fail(new NotesUnavailable({ reason: "room-not-open" })));
        });

      // Pairing never reaches the room, so a spend or a wish before the first note opens it.
      const inOpenRoom = (
        pairId: PairId,
        attempt: () => Effect.Effect<RoomDecision, NotesUnavailable>,
      ) =>
        Effect.flatMap(attempt(), (decision) =>
          isNotOpen(decision)
            ? openRoom(pairId).pipe(Effect.andThen(attempt()))
            : Effect.succeed(decision),
        );

      /** The entry of `kind` an accepted decision entered, or the first one a retry repeats. */
      const entryOf = (
        decision: RoomDecision & { readonly _tag: "Accepted" },
        kind: CoinEntry["kind"],
      ) => {
        for (const output of decision.outputs) {
          if (output._tag === "CoinsEntered" && output.entry.kind === kind) return output.entry;
          if (output._tag === "CoinsRepeated") return output.entry;
        }
        return undefined;
      };

      const spendOf = (decision: RoomDecision & { readonly _tag: "Accepted" }) =>
        entryOf(decision, "spend");

      const buy = Effect.fn("NotesService.buy")(function* (
        userId: UserId,
        request: BuyRequest,
      ): Effect.fn.Return<
        BuyResponse,
        NotesNotFound | NotEnoughCoins | PriceChanged | AlreadyOwned | NotesUnavailable
      > {
        const pairId = yield* pairOf(userId);
        const terms = yield* termsOf(request.expectedPrice);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.buy(pairId, userId, request.id, request.item, terms),
        );
        if (decision._tag === "Rejected") {
          const refused = refusedSpend(decision.rejection);
          // An ink is never for the cat.
          return yield* Effect.fail(
            refused._tag === "CatNotAdopted"
              ? new NotesUnavailable({ reason: "room-refused-buy" })
              : refused,
          );
        }
        const { state, outputs } = decision;
        const entry = spendOf(decision);
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "buy-not-entered" }));
        }
        // A retry answers as the first buy did, with today's balance.
        const granted = outputs.some((output) => output._tag === "CoinsRepeated")
          ? state.inks.filter((ink) => ink === entry.ref)
          : outputs.flatMap((output) => (output._tag === "InksGranted" ? output.inks : []));
        return { entry, balance: state.wallet.balance, granted, owned: owned(state.inks) };
      });

      const shop = Effect.fn("NotesService.shop")(function* (
        userId: UserId,
      ): Effect.fn.Return<ShopResponse, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        return yield* openedRead(pairId, () => rooms.shop(pairId));
      });

      const order = Effect.fn("NotesService.order")(function* (
        userId: UserId,
        request: OrderRequest,
        passFor?: (pairId: PairId) => Effect.Effect<PlayPass, NotesUnavailable>,
      ): Effect.fn.Return<
        OrderResponse,
        | NotesNotFound
        | NotEnoughCoins
        | PriceChanged
        | AlreadyOwned
        | CatNotAdopted
        | PlusNeeded
        | NotesUnavailable
      > {
        const pairId = yield* pairOf(userId);
        const terms = yield* termsOf(request.expectedPrice);
        const metered = passFor !== undefined && isPlusOffer(request.offer);
        const pass = metered ? yield* passFor(pairId) : undefined;
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.order(
            pairId,
            userId,
            request.id,
            request.offer,
            request.utcOffsetSeconds,
            terms,
            pass,
          ),
        );
        if (decision._tag === "Rejected" && decision.rejection._tag === "NeedsPlus")
          return yield* Effect.fail(new PlusNeeded());
        if (decision._tag === "Rejected")
          return yield* Effect.fail(refusedSpend(decision.rejection));
        const entry = spendOf(decision);
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "order-not-entered" }));
        }
        return { entry, shop: shopOf(decision.state) };
      });

      const setWish = Effect.fn("NotesService.setWish")(function* (
        userId: UserId,
        request: WishRequest,
      ): Effect.fn.Return<ShopResponse, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const items = yield* shopStore.active.pipe(
          Effect.mapError((cause) => new NotesUnavailable({ reason: "shop-unavailable", cause })),
        );
        const offered = items.some((item) => item.id === request.item);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.setWish(pairId, userId, request.item, request.wished, offered),
        );
        return decision._tag === "Accepted"
          ? shopOf(decision.state)
          : yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-wish" }));
      });

      const changeLayout = Effect.fn("NotesService.changeLayout")(function* (
        userId: UserId,
        request: LayoutRequest,
      ): Effect.fn.Return<LayoutResponse, NotesNotFound | LayoutRefused | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.changeLayout(pairId, userId, request.id, request.change),
        );
        if (decision._tag === "Rejected") {
          return decision.rejection._tag === "LayoutRefused"
            ? yield* Effect.fail(new LayoutRefused({ reason: decision.rejection.reason }))
            : yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-layout" }));
        }
        const repeated = decision.outputs.some((output) => output._tag === "LayoutRepeated");
        return { result: repeated ? "duplicate" : "applied", shop: shopOf(decision.state) };
      });

      /** What a gift entry gave: its coins, or the piece an amount-0 entry names. */
      const rewardOf = (entry: CoinEntry): GiftReward =>
        entry.amount > 0
          ? { _tag: "Coins", coins: entry.amount }
          : { _tag: "Item", item: decodeItemId(entry.ref) };

      const openGift = Effect.fn("NotesService.openGift")(function* (
        userId: UserId,
        request: OpenGiftRequest,
      ): Effect.fn.Return<OpenGiftResponse, NotesNotFound | GiftTaken | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.openGift(pairId, userId, request.utcOffsetSeconds),
        );
        if (decision._tag === "Rejected") {
          const { rejection } = decision;
          return yield* Effect.fail(
            rejection._tag === "GiftTaken"
              ? new GiftTaken({ day: rejection.day })
              : new NotesUnavailable({ reason: "room-refused-gift" }),
          );
        }
        const entry = entryOf(decision, "gift");
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "gift-not-entered" }));
        }
        const opened = decision.outputs.find((output) => output._tag === "GiftOpened");
        const reward = opened?._tag === "GiftOpened" ? opened.reward : rewardOf(entry);
        return { entry, reward, shop: shopOf(decision.state) };
      });

      const claimBonus = Effect.fn("NotesService.claimBonus")(function* (
        userId: UserId,
        request: ClaimBonusRequest,
      ): Effect.fn.Return<
        ClaimBonusResponse,
        NotesNotFound | CollectionIncomplete | BonusTaken | NotesUnavailable
      > {
        const pairId = yield* pairOf(userId);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.claimBonus(pairId, userId, request.collection),
        );
        if (decision._tag === "Rejected") {
          const { rejection } = decision;
          return yield* Effect.fail(
            rejection._tag === "CollectionIncomplete"
              ? new CollectionIncomplete({ collection: rejection.collection })
              : rejection._tag === "BonusTaken"
                ? new BonusTaken({ collection: rejection.collection })
                : rejection._tag === "NotOffered"
                  ? new NotesNotFound()
                  : new NotesUnavailable({ reason: "room-refused-bonus" }),
          );
        }
        const entry = entryOf(decision, "bonus");
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "bonus-not-entered" }));
        }
        return { entry, shop: shopOf(decision.state) };
      });

      const earn = Effect.fn("NotesService.earn")(function* (
        userId: UserId,
        request: EarnRequest,
      ): Effect.fn.Return<EarnResponse, NotesNotFound | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const decision = yield* inOpenRoom(pairId, () =>
          rooms.earn(pairId, userId, request.event, request.utcOffsetSeconds),
        );
        if (decision._tag === "Rejected") {
          return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-earn" }));
        }
        // No entry when the day's cap was already met.
        const entry = entryOf(decision, "earn");
        return {
          balance: decision.state.wallet.balance,
          ...(entry === undefined ? {} : { entry }),
        };
      });

      const walletBalance = Effect.fn("NotesService.walletBalance")(function* (pairId: PairId) {
        return (yield* openedRead(pairId, () => rooms.shop(pairId))).balance;
      });

      const creditPurchase = Effect.fn("NotesService.creditPurchase")(function* (
        pairId: PairId,
        credit: PurchaseCredit,
      ) {
        const decision = yield* inOpenRoom(pairId, () => rooms.creditPurchase(pairId, credit));
        if (decision._tag === "Rejected") {
          return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-purchase" }));
        }
        const entry = entryOf(decision, credit.kind);
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "purchase-not-entered" }));
        }
        return { balance: decision.state.wallet.balance, coins: Math.abs(entry.amount) };
      });

      const pairShop = Effect.fn("NotesService.pairShop")(function* (pairId: PairId) {
        return yield* openedRead(pairId, () => rooms.shop(pairId));
      });

      const grantPiece = Effect.fn("NotesService.grantPiece")(function* (
        pairId: PairId,
        piece: ParcelOffer,
      ) {
        const grant = () => {
          switch (piece._tag) {
            case "Ink":
              return rooms.grantInks(pairId, [piece.ink]);
            case "Item":
              return rooms.grantItems(pairId, [piece.item]);
            case "Postage":
              return rooms.grantPostage(pairId, [piece.postage]);
          }
        };
        const decision = yield* inOpenRoom(pairId, grant);
        if (decision._tag === "Rejected") {
          return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-grant" }));
        }
        return shopOf(decision.state);
      });

      return NotesService.of({
        uploadImage,
        readImage,
        sendNote,
        inks,
        coins,
        buy,
        shop,
        order,
        changeLayout,
        setWish,
        openGift,
        claimBonus,
        earn,
        walletBalance,
        creditPurchase,
        pairShop,
        grantPiece,
        history,
      });
    }),
  );
}
