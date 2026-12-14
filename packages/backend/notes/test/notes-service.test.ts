import { Effect, Exit, Layer, Schema } from "effect";
import { describe, expect, it } from "vitest";
import { CatGameId, CatLook, CatName, NatureSeed } from "@billet/contracts-domain/cat";
import { CoinEntryId, dailyEarnCaps } from "@billet/contracts-domain/coins";
import { welcomeCoins } from "@billet/contracts-domain/shop";
import { IdempotencyKey, MediaKey, type UserId } from "@billet/contracts-domain/ids";
import type { CompactStrokes } from "@billet/contracts-domain/ink";
import { freeInk, InkId, inks } from "@billet/contracts-domain/inks";
import { SendNoteRequest } from "@billet/contracts-http-api/note";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PairingUnavailable } from "@billet/backend-pairing/pairing-error";
import { MediaStore, mediaPrefix } from "../src/media-store.ts";
import {
  AlreadyOwned,
  InkNotOwned,
  InvalidNote,
  NotEnoughCoins,
  PostageNotOwned,
  NotesNotFound,
  NotesUnavailable,
} from "../src/notes-error.ts";
import { compactBudget, NotesService } from "../src/notes-service.ts";
import { PairRooms } from "../src/pair-rooms.ts";
import { makeWorld, pair, user } from "./fake-world.ts";
import { plainExit } from "@billet/backend-observability/test/plain-exit";

const ana = user("ana");
const ben = user("ben");
const cal = user("cal");
const dee = user("dee");
const eve = user("eve");
const pairA = pair("pair-a");
const pairB = pair("pair-b");
const catName = Schema.decodeUnknownSync(CatName)("Mochi");
const look = Schema.decodeUnknownSync(CatLook)({ model: "marmalade", coat: "natural" });

const png = Uint8Array.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0xff]);
const jpeg = Uint8Array.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46]);
const ascii = (text: string) => [...text].map((character) => character.charCodeAt(0));
/** An ISO-BMFF file: a box size, then `ftyp` and the major brand. */
const isoFile = (brand: string) =>
  Uint8Array.from([0x00, 0x00, 0x00, 0x18, ...ascii("ftyp"), ...ascii(brand), 0, 0, 0, 0]);

const world = () =>
  makeWorld([
    [pairA, ana, ben],
    [pairB, cal, dee],
  ]);

const run = <A, E>(
  layer: ReturnType<typeof world>["layer"],
  use: (notes: NotesService["Service"]) => Effect.Effect<A, E>,
) =>
  Effect.runPromise(
    Effect.exit(
      NotesService.use(use).pipe(Effect.provide(NotesService.layer.pipe(Layer.provide(layer)))),
    ),
  ).then(plainExit);

const failed = (error: unknown) => Exit.fail(error);

let keyCount = 0;
/** A new key each time, so repeated sends are different notes unless a test reuses a key. */
const newKey = () =>
  Schema.decodeSync(IdempotencyKey)(
    `00000000-0000-4000-8000-${String((keyCount += 1)).padStart(12, "0")}`,
  );

const photo = (image: MediaKey) =>
  SendNoteRequest.cases.Photo.make({
    key: newKey(),
    image,
    width: 4032,
    height: 3024,
    preview: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
  });

/** Fills up with one-digit points, four bytes a pair, then makes up the rest in the width's digits. */
const compactOfSize = (size: number): CompactStrokes => {
  const compactWith = (width: number, points: ReadonlyArray<number>): CompactStrokes => ({
    version: 1,
    strokes: [{ color: "#000000", width, points }],
  });
  const length = (compact: CompactStrokes) => JSON.stringify(compact).length;
  const pairs = Math.floor((size - length(compactWith(1, [])) + 1) / 4);
  const points = Array.from({ length: 2 * pairs }, () => 1);
  return compactWith(10 ** (size - length(compactWith(1, points))), points);
};

describe("uploadImage", () => {
  it("stores the bytes under the couple's prefix", async () => {
    const { layer, objects } = world();
    const key = await Effect.runPromise(
      NotesService.use((notes) => notes.uploadImage(ana, png)).pipe(
        Effect.provide(NotesService.layer.pipe(Layer.provide(layer))),
      ),
    );
    expect(key.startsWith(mediaPrefix(pairA))).toBe(true);
    expect(objects.get(key)).toEqual(png);
  });

  it.each([
    ["a PNG", png, ".png"],
    ["a JPEG", jpeg, ".jpg"],
    ["an iPhone HEIC", isoFile("heic"), ".heic"],
    ["a generic HEIF", isoFile("mif1"), ".heic"],
  ])("stores %s under a key with its extension", async (_, bytes, extension) => {
    const { layer, objects } = world();
    const outcome = await run(layer, (notes) => notes.uploadImage(ana, bytes));
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      expect(outcome.value.startsWith(`${mediaPrefix(pairA)}notes/`)).toBe(true);
      expect(outcome.value.endsWith(extension)).toBe(true);
      expect(objects.get(outcome.value)).toEqual(bytes);
    }
  });

  it.each([
    ["empty", new Uint8Array()],
    ["too short for a signature", png.slice(0, 7)],
    ["a JPEG cut short", jpeg.slice(0, 2)],
    ["a GIF", Uint8Array.from(ascii("GIF89a"))],
    ["an MP4 video", isoFile("isom")],
    ["an ISO file cut before its brand", isoFile("heic").slice(0, 10)],
  ])("refuses bytes that are %s", async (_, bytes) => {
    const { layer, objects } = world();
    expect(await run(layer, (notes) => notes.uploadImage(ana, bytes))).toEqual(
      failed(new InvalidNote()),
    );
    expect(objects.size).toBe(0);
  });

  it("refuses a user with no partner", async () => {
    const { layer, objects } = world();
    expect(await run(layer, (notes) => notes.uploadImage(eve, png))).toEqual(
      failed(new NotesNotFound()),
    );
    expect(objects.size).toBe(0);
  });
});

describe("readImage", () => {
  it("gives the partner the bytes, and nobody else", async () => {
    const { layer } = world();
    const read = (reader: UserId) =>
      run(layer, (notes) =>
        notes.uploadImage(ana, png).pipe(Effect.flatMap((key) => notes.readImage(reader, key))),
      );
    expect(await read(ben)).toEqual(Exit.succeed(png));
    expect(await read(cal)).toEqual(failed(new NotesNotFound()));
    expect(await read(eve)).toEqual(failed(new NotesNotFound()));
  });

  it("never asks the bucket about another couple's key", async () => {
    const { layer, media } = world();
    const forbidden = Effect.die("the bucket was read");
    const guarded = Layer.merge(
      layer,
      Layer.succeed(MediaStore, { ...media, get: () => forbidden, has: () => forbidden }),
    );
    const key = Schema.decodeSync(MediaKey)(`${mediaPrefix(pairB)}notes/1.png`);
    expect(await run(guarded, (notes) => notes.readImage(ana, key))).toEqual(
      failed(new NotesNotFound()),
    );
  });

  it("gives another couple the 404 of a missing image for a JPEG too", async () => {
    const { layer } = world();
    const read = (reader: UserId) =>
      run(layer, (notes) =>
        notes.uploadImage(ana, jpeg).pipe(Effect.flatMap((key) => notes.readImage(reader, key))),
      );
    expect(await read(ben)).toEqual(Exit.succeed(jpeg));
    expect(await read(cal)).toEqual(failed(new NotesNotFound()));
  });

  it("does not treat a pair id that only starts the same as the same prefix", async () => {
    const { layer } = world();
    const key = Schema.decodeSync(MediaKey)(`${mediaPrefix(pairA).slice(0, -1)}-2/notes/1.png`);
    expect(await run(layer, (notes) => notes.readImage(ana, key))).toEqual(
      failed(new NotesNotFound()),
    );
  });
});

describe("sendNote", () => {
  it("returns the first note for a key sent again, and stores it once", async () => {
    const { layer } = world();
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const image = yield* notes.uploadImage(ana, png);
        const request = photo(image);
        const first = yield* notes.sendNote(ana, request);
        const again = yield* notes.sendNote(ana, request);
        return { first, again, history: yield* notes.history(ana, 0, 10) };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      expect(outcome.value.again).toEqual(outcome.value.first);
      expect(outcome.value.history).toEqual([{ seq: 1, note: outcome.value.first }]);
    }
  });

  const sendTwice = (notes: NotesService["Service"]) =>
    Effect.gen(function* () {
      const image = yield* notes.uploadImage(ana, png);
      const first = yield* notes.sendNote(ana, photo(image));
      const second = yield* notes.sendNote(ben, photo(image));
      return { first, second, history: yield* notes.history(ben, 0, 10) };
    });

  it("opens the room on the first note, then appends in order", async () => {
    const { layer } = world();
    const exit = await run(layer, sendTwice);
    expect(Exit.isSuccess(exit)).toBe(true);
    if (Exit.isSuccess(exit)) {
      const { first, second, history } = exit.value;
      expect(history).toEqual([
        { seq: 1, note: first },
        { seq: 2, note: second },
      ]);
      expect([first.author, second.author]).toEqual([ana, ben]);
    }
  });

  it("stamps a photo with its size, preview and caption, and leaves out a caption not sent", async () => {
    const { layer } = world();
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const image = yield* notes.uploadImage(ana, jpeg);
        const captioned = yield* notes.sendNote(
          ana,
          SendNoteRequest.cases.Photo.make({ ...photo(image), caption: "the bridge 🌉" }),
        );
        const bare = yield* notes.sendNote(ben, photo(image));
        return { image, captioned, bare };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { image, captioned, bare } = outcome.value;
      const shape = { _tag: "Photo", image, width: 4032, height: 3024 };
      expect(captioned).toMatchObject({ ...shape, author: ana, caption: "the bridge 🌉" });
      expect(bare).toMatchObject({
        ...shape,
        author: ben,
        preview: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
      });
      expect(bare).not.toHaveProperty("caption");
    }
  });

  it("refuses an image outside the couple's prefix, or one never uploaded", async () => {
    const { layer } = world();
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const theirs = yield* notes.uploadImage(cal, png);
        const ghost = Schema.decodeSync(MediaKey)(`${mediaPrefix(pairA)}notes/ghost.png`);
        return [
          plainExit(yield* Effect.exit(notes.sendNote(ana, photo(theirs)))),
          plainExit(yield* Effect.exit(notes.sendNote(ana, photo(ghost)))),
          yield* notes.history(ana, 0, 10),
        ];
      }),
    );
    expect(outcome).toEqual(
      Exit.succeed([failed(new NotesNotFound()), failed(new NotesNotFound()), []]),
    );
  });

  it("stores a text note with no image, its paper kept and the server's fields stamped", async () => {
    const { layer } = world();
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const sent = yield* notes.sendNote(
          ana,
          SendNoteRequest.cases.Text.make({
            key: newKey(),
            text: "hi 💛",
            paper: "blush",
            ink: freeInk,
          }),
        );
        const bare = yield* notes.sendNote(
          ben,
          SendNoteRequest.cases.Text.make({ key: newKey(), text: "hey", ink: freeInk }),
        );
        return { sent, bare, history: yield* notes.history(ben, 0, 10) };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { sent, bare, history } = outcome.value;
      expect(sent).toMatchObject({ _tag: "Text", author: ana, text: "hi 💛", paper: "blush" });
      expect(bare).toMatchObject({ _tag: "Text", author: ben, text: "hey" });
      expect(bare).not.toHaveProperty("paper");
      expect(history).toEqual([
        { seq: 1, note: sent },
        { seq: 2, note: bare },
      ]);
    }
  });

  it("refuses a text note in an ink the pair has not bought, then takes it once granted", async () => {
    const { layer, pairRooms } = world();
    const rose = Schema.decodeUnknownSync(InkId)("ink-rose");
    const write = (notes: NotesService["Service"], author: UserId) =>
      notes.sendNote(
        author,
        SendNoteRequest.cases.Text.make({ key: newKey(), text: "hi", ink: rose }),
      );
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const refused = yield* Effect.flip(write(notes, ana));
        const before = yield* notes.inks(ben);
        yield* pairRooms.grantInks(pairA, [rose]);
        const sent = yield* write(notes, ben);
        const after = yield* notes.inks(ana);
        const elsewhere = yield* notes.inks(cal);
        return {
          refused,
          before,
          sent,
          after,
          elsewhere,
          history: yield* notes.history(ana, 0, 10),
        };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { refused, before, sent, after, elsewhere, history } = outcome.value;
      expect(refused).toEqual(new InkNotOwned({ ink: rose }));
      expect(before).toEqual({ inks, owned: [freeInk] });
      expect(sent).toMatchObject({ _tag: "Text", author: ben, ink: rose });
      expect(after.owned).toEqual([freeInk, rose]);
      expect(elsewhere.owned).toEqual([freeInk]);
      expect(history).toEqual([{ seq: 1, note: sent }]);
    }
  });

  it("refuses a stamp or seal the pair has not unlocked, and takes it once either partner buys it", async () => {
    const { layer } = world();
    const write = (notes: NotesService["Service"], author: UserId, postage: object) =>
      notes.sendNote(
        author,
        SendNoteRequest.cases.Text.make({ key: newKey(), text: "hi", ink: freeInk, ...postage }),
      );
    const unlock = (notes: NotesService["Service"], id: IdempotencyKey, postage: "stamp-moon") =>
      notes.order(ana, { id, offer: { _tag: "Postage", postage }, expectedPrice: 30 });
    const orderId = newKey();
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        const plain = yield* write(notes, ana, {});
        const stamped = yield* Effect.flip(write(notes, ana, { stamp: "moon" }));
        const bought = yield* unlock(notes, orderId, "stamp-moon");
        const retried = yield* unlock(notes, orderId, "stamp-moon");
        const sent = yield* write(notes, ben, { stamp: "moon" });
        const sealed = yield* Effect.flip(write(notes, ben, { stamp: "moon", seal: "rose" }));
        const elsewhere = yield* Effect.flip(write(notes, cal, { stamp: "moon" }));
        const owned = yield* Effect.flip(unlock(notes, newKey(), "stamp-moon"));
        return { plain, stamped, bought, retried, sent, sealed, elsewhere, owned };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { plain, stamped, bought, retried, sent, sealed, elsewhere, owned } = outcome.value;
      expect(plain).not.toHaveProperty("stamp");
      expect(stamped).toEqual(new PostageNotOwned({ postage: "stamp-moon" }));
      expect(bought.entry).toMatchObject({ kind: "spend", amount: -30, ref: "stamp-moon" });
      expect(bought.shop.postage).toEqual(["stamp-moon"]);
      expect(retried.entry).toEqual(bought.entry);
      expect(retried.shop.balance).toBe(bought.shop.balance);
      expect(sent).toMatchObject({ _tag: "Text", author: ben, stamp: "moon" });
      expect(sealed).toEqual(new PostageNotOwned({ postage: "seal-rose" }));
      expect(elsewhere).toEqual(new PostageNotOwned({ postage: "stamp-moon" }));
      expect(owned).toEqual(new AlreadyOwned({ itemId: "stamp-moon" }));
    }
  });

  it("refuses a seal the balance cannot pay, charging nothing", async () => {
    const { layer, pairRooms } = world();
    // Welcome coins alone don't reach a 45-coin seal.
    const topUp = 30;
    const start = welcomeCoins + topUp;
    const seal = (notes: NotesService["Service"], postage: "seal-plum" | "seal-rose") =>
      notes.order(cal, { id: newKey(), offer: { _tag: "Postage", postage } });
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        yield* notes.shop(cal);
        yield* pairRooms.creditPurchase(pairB, {
          kind: "purchase",
          id: Schema.decodeSync(CoinEntryId)("purchase:seal-topup"),
          ref: "pack",
          coins: topUp,
        });
        const first = yield* seal(notes, "seal-plum");
        const poor = yield* Effect.flip(seal(notes, "seal-rose"));
        return { first, poor, after: yield* notes.shop(dee) };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { first, poor, after } = outcome.value;
      expect(first.shop.balance).toBe(start - 45);
      expect(poor).toEqual(new NotEnoughCoins({ needed: 45, have: start - 45 }));
      expect(after.balance).toBe(start - 45);
      expect(after.postage).toEqual(["seal-plum"]);
    }
  });

  it("buys an ink with coins the pair earned, once per id, and refuses what it cannot", async () => {
    const { layer, pairRooms } = world();
    const topUp = 30;
    const rose = Schema.decodeUnknownSync(InkId)("ink-rose");
    const yarn = Schema.decodeUnknownSync(CatGameId)("yarn");
    const buyRose = (notes: NotesService["Service"], id: IdempotencyKey) =>
      notes.buy(ana, { id, item: rose });
    const outcome = await run(layer, (notes) =>
      Effect.gen(function* () {
        yield* notes.sendNote(
          ana,
          SendNoteRequest.cases.Text.make({ key: newKey(), text: "hi", ink: freeInk }),
        );
        const seed = Schema.decodeUnknownSync(NatureSeed)("7");
        yield* pairRooms.saveCat(pairA, ana, { name: catName, look, utcOffsetSeconds: 0 }, seed);
        // The caps cut the four wins to 3+1 and the five notes to 1+1+1. With the welcome coins
        // that is short of rose's 60, so a pack tops it up before the buy.
        for (let n = 0; n < 4; n++) {
          yield* pairRooms.recordCatEvent(pairA, ben, {
            id: newKey(),
            event: { _tag: "GamePlayed", game: yarn, score: 1, won: true },
          });
          yield* notes.sendNote(
            ben,
            SendNoteRequest.cases.Text.make({ key: newKey(), text: "hi", ink: freeInk }),
          );
        }
        const earned = yield* notes.coins(ben, undefined, 100);
        yield* pairRooms.creditPurchase(pairA, {
          kind: "purchase",
          id: Schema.decodeSync(CoinEntryId)("purchase:rose-topup"),
          ref: "pack",
          coins: topUp,
        });
        const id = newKey();
        const bought = yield* buyRose(notes, id);
        const retried = yield* buyRose(notes, id);
        const twice = yield* Effect.flip(buyRose(notes, newKey()));
        const after = yield* notes.coins(ana, earned.entries.at(-1)?.id, 100);
        return { earned, bought, retried, twice, after };
      }),
    );
    expect(Exit.isSuccess(outcome)).toBe(true);
    if (Exit.isSuccess(outcome)) {
      const { earned, bought, retried, twice, after } = outcome.value;
      const earnedCoins = dailyEarnCaps.games + dailyEarnCaps.notes;
      expect(earned.balance).toBe(welcomeCoins + earnedCoins);
      expect(earned.entries.map((e) => e.kind)).toEqual(["gift", ...Array(5).fill("earn")]);
      const left = welcomeCoins + earnedCoins + topUp - 60;
      expect(bought).toMatchObject({
        entry: { kind: "spend", amount: -60, ref: rose },
        balance: left,
        granted: [rose],
        owned: [freeInk, rose],
      });
      expect(retried).toEqual(bought);
      expect(twice).toEqual(new AlreadyOwned({ itemId: rose }));
      expect(after).toMatchObject({ balance: left });
      expect(after.entries.map((entry) => entry.kind)).toEqual(["purchase", "spend"]);
      expect(after.entries.at(-1)).toEqual(bought.entry);
    }
  });

  it("answers inks with NotesNotFound for a caller with no pair", async () => {
    const outcome = await run(world().layer, (notes) => notes.inks(eve));
    expect(outcome).toEqual(failed(new NotesNotFound()));
  });

  it("takes a compact rendition at the budget and refuses one byte more", async () => {
    const { layer } = world();
    const send = (size: number) =>
      run(layer, (notes) =>
        notes.uploadImage(ana, png).pipe(
          Effect.flatMap((image) =>
            notes.sendNote(
              ana,
              SendNoteRequest.cases.Drawing.make({
                key: newKey(),
                image,
                compact: compactOfSize(size),
              }),
            ),
          ),
        ),
      );
    expect(JSON.stringify(compactOfSize(compactBudget))).toHaveLength(compactBudget);
    expect(Exit.isSuccess(await send(compactBudget))).toBe(true);
    expect(await send(compactBudget + 1)).toEqual(failed(new InvalidNote()));
  });

  it("is unavailable, not lost, when the room refuses after opening", async () => {
    const { layer, pairRooms } = world();
    const refusing = Layer.merge(
      layer,
      Layer.succeed(PairRooms, {
        ...pairRooms,
        open: () => Effect.die("the room is already open"),
        sendNote: () =>
          Effect.succeed({
            _tag: "Rejected" as const,
            rejection: { _tag: "NotAMember" as const, user: ana },
          }),
      }),
    );
    const outcome = await run(refusing, (notes) =>
      notes.uploadImage(ana, png).pipe(Effect.flatMap((key) => notes.sendNote(ana, photo(key)))),
    );
    expect(outcome).toEqual(failed(new NotesUnavailable({ reason: "room-refused-note" })));
  });

  it("does not open a room for a pair that ended while the note was on its way", async () => {
    const { layer, repository, media } = world();
    const ended = Layer.mergeAll(
      layer,
      Layer.succeed(PairingRepository, {
        ...repository,
        findMembers: () => Effect.succeed([]),
      }),
      Layer.succeed(MediaStore, media),
    );
    const outcome = await run(ended, (notes) =>
      notes.uploadImage(ana, png).pipe(Effect.flatMap((key) => notes.sendNote(ana, photo(key)))),
    );
    expect(outcome).toEqual(failed(new NotesNotFound()));
  });
});

describe("metrics", () => {
  const sendOnce = (
    notes: NotesService["Service"],
    author: typeof ana,
    request?: SendNoteRequest,
  ) =>
    notes
      .uploadImage(author, png)
      .pipe(Effect.flatMap((image) => notes.sendNote(author, request ?? photo(image))));

  it("counts a stored note once, for its author and pair, with a name and no content", async () => {
    const { layer, recorded } = world();
    await run(layer, (notes) => sendOnce(notes, ana));
    expect(recorded).toEqual([{ userId: ana, pairId: pairA, name: "NoteSent" }]);
  });

  it("counts nothing for a note that was refused", async () => {
    const { layer, recorded } = world();
    await run(layer, (notes) =>
      notes.sendNote(
        ana,
        photo(Schema.decodeSync(MediaKey)(`${mediaPrefix(pairA)}notes/ghost.png`)),
      ),
    );
    expect(recorded).toEqual([]);
  });

  it("counts a send repeated under one key once", async () => {
    const { layer, recorded } = world();
    await run(layer, (notes) =>
      Effect.gen(function* () {
        const image = yield* notes.uploadImage(ana, png);
        const request = photo(image);
        yield* notes.sendNote(ana, request);
        yield* notes.sendNote(ana, request);
        yield* notes.sendNote(ana, request);
      }),
    );
    expect(recorded).toHaveLength(1);
  });

  it("counts each partner's notes under their own name", async () => {
    const { layer, recorded } = world();
    await run(layer, (notes) =>
      Effect.gen(function* () {
        yield* sendOnce(notes, ana);
        yield* sendOnce(notes, ben);
        yield* sendOnce(notes, ana);
      }),
    );
    expect(recorded.map(({ userId }) => userId)).toEqual([ana, ben, ana]);
  });
});

describe("history", () => {
  it("is empty for a couple who haven't sent anything", async () => {
    const { layer } = world();
    expect(await run(layer, (notes) => notes.history(ana, 0, 10))).toEqual(Exit.succeed([]));
  });

  it("refuses a user with no partner", async () => {
    const { layer } = world();
    expect(await run(layer, (notes) => notes.history(eve, 0, 10))).toEqual(
      failed(new NotesNotFound()),
    );
  });

  it("is unavailable when the directory can't be read", async () => {
    const { layer, repository } = world();
    const down = Layer.merge(
      layer,
      Layer.succeed(PairingRepository, {
        ...repository,
        findPair: () => Effect.fail(new PairingUnavailable({ reason: "directory-unavailable" })),
      }),
    );
    expect(await run(down, (notes) => notes.history(ana, 0, 10))).toEqual(
      failed(new NotesUnavailable({ reason: "directory-unavailable" })),
    );
  });
});

describe("coins bought with money", () => {
  const entryId = Schema.decodeSync(CoinEntryId);
  const pack = "com.ourio.app.coins.550";
  const purchase = entryId("purchase:2000");

  it("opens the room and pays the pack into the wallet the pair reads, once", async () => {
    const outcome = await run(world().layer, (notes) =>
      Effect.gen(function* () {
        const credit = { kind: "purchase" as const, id: purchase, ref: pack, coins: 550 };
        const first = yield* notes.creditPurchase(pairA, credit);
        const again = yield* notes.creditPurchase(pairA, credit);
        const refunded = yield* notes.creditPurchase(pairA, {
          kind: "refund",
          id: entryId("refund:2000"),
          ref: pack,
          reverses: purchase,
        });
        const coins = yield* notes.coins(ben, undefined, 100);
        return { first, again, refunded, coins, balance: yield* notes.walletBalance(pairA) };
      }),
    );
    expect(outcome).toEqual(
      Exit.succeed({
        // The welcome coins come with the room.
        first: { balance: welcomeCoins + 550, coins: 550 },
        again: { balance: welcomeCoins + 550, coins: 550 },
        refunded: { balance: welcomeCoins, coins: 550 },
        coins: {
          balance: welcomeCoins,
          entries: [
            expect.objectContaining({ id: "gift:welcome" }),
            expect.objectContaining({ id: "purchase:2000", kind: "purchase", amount: 550 }),
            expect.objectContaining({ id: "refund:2000", kind: "refund", amount: -550 }),
          ],
        },
        balance: welcomeCoins,
      }),
    );
  });
});
