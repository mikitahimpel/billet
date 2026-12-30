import { Effect, Layer } from "effect";
import { TestClock } from "effect/testing";
import { describe, expect, it } from "vitest";
import type { EpochMillis } from "@billet/contracts-domain/ids";
import type { PlayPlus } from "@billet/contracts-http-api/play";
import { RoomStore } from "../src/room-store.ts";
import {
  applianceNeedsPlus,
  decidePlayClaim,
  kitchenAccessOf,
  type PlayFreeRow,
  type PlayPass,
  PlayRoom,
  playAccessOf,
  playGameOfPairGame,
  playKitchenOf,
} from "../src/play.ts";
import { memoryPlayFree } from "./memory-play-store.ts";
import { active, alice, bob, mallory, vacant } from "./samples.ts";

const at = 7 as EpochMillis;
const used: PlayFreeRow = { game: "checkers", ref: "c-1", at: 1 as EpochMillis };

describe("decidePlayClaim", () => {
  const cases: ReadonlyArray<{
    readonly name: string;
    readonly free: PlayFreeRow | undefined;
    readonly ref: string;
    readonly pass: PlayPass;
    readonly claim: ReturnType<typeof decidePlayClaim>;
  }> = [
    { name: "plus, none used", free: undefined, ref: "c-1", pass: "plus", claim: { _tag: "Go" } },
    { name: "plus, used", free: used, ref: "c-2", pass: "plus", claim: { _tag: "Go" } },
    {
      name: "open, none used: the free one",
      free: undefined,
      ref: "c-1",
      pass: "open",
      claim: { _tag: "Go", write: { game: "checkers", ref: "c-1", at } },
    },
    { name: "open, used", free: used, ref: "c-2", pass: "open", claim: { _tag: "Go" } },
    {
      name: "metered, none used: the free one",
      free: undefined,
      ref: "c-1",
      pass: "metered",
      claim: { _tag: "Go", write: { game: "checkers", ref: "c-1", at } },
    },
    {
      name: "metered, the free one again",
      free: used,
      ref: "c-1",
      pass: "metered",
      claim: { _tag: "Go" },
    },
    {
      name: "metered, used",
      free: used,
      ref: "c-2",
      pass: "metered",
      claim: { _tag: "NeedsPlus" },
    },
  ];

  it.each(cases)("$name", ({ free, ref, pass, claim }) => {
    expect(decidePlayClaim(free, "checkers", ref, pass, at)).toEqual(claim);
  });
});

describe("playAccessOf", () => {
  const table: ReadonlyArray<readonly [PlayPlus, boolean, string]> = [
    ["active", false, "plus"],
    ["active", true, "plus"],
    ["closed", false, "free"],
    ["closed", true, "free"],
    ["offered", false, "freeGameLeft"],
    ["offered", true, "locked"],
  ];

  it.each(table)("Plus %s, used %s: %s", (plus, isUsed, access) => {
    expect(playAccessOf(plus, isUsed)).toBe(access);
  });

  it("meters every pair game but the kitchen", () => {
    expect(playGameOfPairGame("sudoku")).toBe("sudoku");
    expect(playGameOfPairGame("shelf")).toBe("shelf");
    expect(playGameOfPairGame("keys")).toBe("keys");
    expect(playGameOfPairGame("checkers")).toBe("checkers");
    expect(playGameOfPairGame("kitchen")).toBeUndefined();
  });
});

describe("kitchenAccessOf", () => {
  const table: ReadonlyArray<readonly [PlayPlus, boolean, string]> = [
    ["active", false, "free"],
    ["active", true, "plus"],
    ["closed", false, "free"],
    ["closed", true, "free"],
    ["offered", false, "free"],
    ["offered", true, "locked"],
  ];

  it.each(table)("Plus %s, listed %s: %s", (plus, listed, access) => {
    expect(kitchenAccessOf(plus, listed)).toBe(access);
  });
});

describe("playKitchenOf", () => {
  it("lists every recipe by id and every appliance, all free while nothing is Plus", () => {
    const kitchen = playKitchenOf("offered");
    expect(kitchen.recipes.map((entry) => entry.recipe)).toEqual([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(kitchen.appliances.map((entry) => entry.appliance)).toEqual([
      "stove",
      "blender",
      "mixer",
      "oven",
    ]);
    const accesses = [...kitchen.recipes, ...kitchen.appliances].map((entry) => entry.access);
    expect(new Set(accesses)).toEqual(new Set(["free"]));
  });

  it("locks only the listed items for a pair offered Plus", () => {
    const lists = { recipes: [7, 8], appliances: ["mixer" as const] };
    const kitchen = playKitchenOf("offered", lists);
    const locked = kitchen.recipes.filter((entry) => entry.access === "locked");
    expect(locked.map((entry) => entry.recipe)).toEqual([7, 8]);
    expect(kitchen.appliances.filter((entry) => entry.access === "locked")).toEqual([
      { appliance: "mixer", access: "locked" },
    ]);
    expect(playKitchenOf("active", lists).recipes[7]).toEqual({ recipe: 7, access: "plus" });
    expect(playKitchenOf("closed", lists).recipes[7]).toEqual({ recipe: 7, access: "free" });
  });
});

describe("applianceNeedsPlus", () => {
  const table: ReadonlyArray<readonly [PlayPass | undefined, boolean, boolean]> = [
    ["metered", true, true],
    ["metered", false, false],
    ["plus", true, false],
    ["open", true, false],
    [undefined, true, false],
  ];

  it.each(table)("pass %s, listed %s: refused %s", (pass, listed, refused) => {
    expect(applianceNeedsPlus("oven", pass, listed ? ["oven"] : [])).toBe(refused);
  });

  it("refuses nothing while no appliance is Plus", () => {
    expect(applianceNeedsPlus("oven", "metered")).toBe(false);
  });
});

describe("PlayRoom", () => {
  const roomWith = (state: typeof active | typeof vacant) => {
    const free = memoryPlayFree();
    const room = Layer.succeed(RoomStore, {
      load: Effect.succeed(state),
    } as unknown as RoomStore["Service"]);
    const layers = Layer.merge(free.layer, room);
    return Effect.runSync(PlayRoom.make.pipe(Effect.provide(layers)));
  };
  const run = <A>(effect: Effect.Effect<A>) =>
    Effect.runPromise(
      TestClock.setTime(5).pipe(Effect.andThen(effect), Effect.provide(TestClock.layer())),
    );
  const hide = (ref: string, pass: PlayPass) =>
    ({ _tag: "Claim", game: "mischief", ref, pass }) as const;

  it("claims the first hide, refuses a second metered one, and lists what is used", async () => {
    const play = roomWith(active);
    expect(await run(play.run(alice, hide("h-1", "metered")))).toEqual({ _tag: "Claimed" });
    expect(await run(play.run(alice, hide("h-1", "metered")))).toEqual({ _tag: "Claimed" });
    expect(await run(play.run(bob, hide("h-2", "metered")))).toEqual({
      _tag: "Refused",
      reason: "NeedsPlus",
    });
    expect(await run(play.run(bob, hide("h-2", "plus")))).toEqual({ _tag: "Claimed" });
    expect(await run(play.run(bob, { _tag: "View" }))).toEqual({
      _tag: "Used",
      games: ["mischief"],
    });
  });

  it("refuses a stranger and a vacant room", async () => {
    expect(await run(roomWith(active).run(mallory, { _tag: "View" }))).toEqual({
      _tag: "Refused",
      reason: "NotOpen",
    });
    expect(await run(roomWith(vacant).run(alice, hide("h-1", "open")))).toEqual({
      _tag: "Refused",
      reason: "NotOpen",
    });
  });
});
