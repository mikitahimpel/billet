import { env } from "cloudflare:workers";
import { runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { NatureSeed } from "@billet/contracts-domain/cat";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { RecordCatEventRequest, SaveCatRequest } from "@billet/contracts-http-api/cat";
import { ROOM_USER_HEADER } from "../src/pair-room-durable-object.ts";
import { testNowOf } from "./test-now.ts";

const alice = Schema.decodeUnknownSync(UserId)("user-alice");
const bob = Schema.decodeUnknownSync(UserId)("user-bob");
const pairId = Schema.decodeUnknownSync(PairId)("pair-1");
const hour = 3_600_000;

type Room = ReturnType<typeof env.LANE_ROOM.get>;

let eventCount = 0;
const care = (event: unknown) =>
  Schema.decodeUnknownSync(RecordCatEventRequest)({
    id: `00000000-0000-4000-8000-${String((eventCount += 1)).padStart(12, "0")}`,
    event,
  });

/** A room with a cat whose day is UTC, so the test instant reads as local time. */
const roomWithCat = async (): Promise<Room> => {
  const room = env.LANE_ROOM.get(env.LANE_ROOM.newUniqueId());
  await room.open(pairId, [alice, bob]);
  const mochi = Schema.decodeSync(SaveCatRequest)({
    name: "Mochi",
    look: { model: "marmalade", coat: "natural" },
    utcOffsetSeconds: 0,
  });
  await room.saveCat(alice, mochi, Schema.decodeSync(NatureSeed)("42"));
  return room;
};

const advance = (room: Room, ms: number) =>
  runInDurableObject(room, (instance) =>
    (instance as unknown as { advanceClock(ms: number): void }).advanceClock(ms),
  );

const alarmAt = (room: Room) => runInDurableObject(room, (_, state) => state.storage.getAlarm());

const nudges = async (room: Room) =>
  (await room.deliveries()).filter((entry) => entry.noteId.startsWith("cat-nudge:"));

const start = testNowOf(env);
/** TEST_NOW is 22:42 UTC: a day later is night, so the nudge waits for 10:00 the day after. */
const morningAfter = Date.parse("2099-11-02T10:00:00.000Z");

describe("the cat's nudge in a room", () => {
  it("is planned for the absent partner, outside the night, and sent once by the alarm", async () => {
    const room = await roomWithCat();
    await room.recordCatEvent(alice, care({ _tag: "Fed", grams: 40 }));
    await advance(room, hour);
    await room.recordCatEvent(alice, care({ _tag: "Petted" }));
    expect(await alarmAt(room)).toBe(morningAfter);

    await advance(room, morningAfter - start - hour);
    expect(await runDurableObjectAlarm(room)).toBe(true);
    const sent = await nudges(room);
    expect(sent).toMatchObject([{ lane: "AlertPush", status: "delivered" }]);
    expect(sent[0]?.noteId).toBe(`cat-nudge:${morningAfter}:${bob}`);
    // Alice has not been back since: nothing more is planned.
    expect(await alarmAt(room)).toBeNull();
    await runDurableObjectAlarm(room);
    expect(await nudges(room)).toHaveLength(1);
  });

  it("drops the absent partner's nudge when they open the app; now the other one left first", async () => {
    const room = await roomWithCat();
    await room.recordCatEvent(alice, care({ _tag: "Fed", grams: 40 }));
    await advance(room, hour);
    await room.recordCatEvent(alice, care({ _tag: "Played" }));
    await advance(room, hour);
    const opened = await room.fetch("https://pair-room/socket", {
      headers: { Upgrade: "websocket", [ROOM_USER_HEADER]: bob },
    });
    expect(opened.status).toBe(101);
    opened.webSocket?.accept();

    await advance(room, morningAfter - start - 2 * hour);
    expect(await runDurableObjectAlarm(room)).toBe(true);
    expect((await nudges(room)).map((entry) => entry.noteId)).toEqual([
      `cat-nudge:${morningAfter}:${alice}`,
    ]);
    opened.webSocket?.close(1000);
  });

  it("is never planned for a partner who turned it off, and is again once on", async () => {
    const room = await roomWithCat();
    expect(await room.setCatNudges(bob, false)).toBe("Saved");
    await room.recordCatEvent(alice, care({ _tag: "Fed", grams: 40 }));
    await advance(room, hour);
    await room.recordCatEvent(alice, care({ _tag: "Petted" }));
    expect(await alarmAt(room)).toBeNull();
    expect(await room.setCatNudges(bob, true)).toBe("Saved");
    expect(await alarmAt(room)).toBe(morningAfter);
  });

  it("refuses a stranger's switch and waits for the room to open", async () => {
    const vacant = env.LANE_ROOM.get(env.LANE_ROOM.newUniqueId());
    expect(await vacant.setCatNudges(bob, false)).toBe("RoomNotOpen");
    const room = await roomWithCat();
    const mallory = Schema.decodeUnknownSync(UserId)("user-mallory");
    expect(await room.setCatNudges(mallory, false)).toBe("NotAMember");
  });

  it("plans nothing before the couple has a cat", async () => {
    const room = env.LANE_ROOM.get(env.LANE_ROOM.newUniqueId());
    await room.open(pairId, [alice, bob]);
    await room.setCatNudges(bob, true);
    expect(await alarmAt(room)).toBeNull();
  });
});
