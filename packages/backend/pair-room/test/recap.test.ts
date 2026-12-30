import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { LocalDay } from "@billet/contracts-domain/coins";
import { ActivityRow } from "../src/activity.ts";
import {
  type RecapGameMove,
  type RecapGuessAnswer,
  type RecapRows,
  recapTallyOf,
  recapWindowOf,
} from "../src/recap.ts";
import { alice, bob } from "./samples.ts";

const hour = 3_600_000;
const day = 24 * hour;
const paris = 3600;
const decodeRow = Schema.decodeUnknownSync(ActivityRow);
const localDay = Schema.decodeSync(LocalDay);

/** Monday 21 December 2026, 00:00 in Paris. */
const monday = Date.UTC(2026, 11, 21) - paris * 1000;
/** Wednesday of the week after, at noon in Paris. */
const now = monday + 9 * day + 12 * hour;
const window = recapWindowOf(now, paris);

let next = 0;
const row = (at: number, doer: unknown, event: unknown) =>
  decodeRow({ id: `test:${(next += 1)}`, at, doer, event });
const by = (user: string) => ({ _tag: "Member", user });
const note = (at: number, user: string, kind: "Drawing" | "Photo" | "Text") =>
  row(at, by(user), { _tag: "NoteSent", note: `n${next}`, kind });

const rows = (over: Partial<RecapRows>): RecapRows => ({
  activity: [],
  guessAnswers: [],
  gameMoves: [],
  ...over,
});

const tally = (over: Partial<RecapRows>) => recapTallyOf(rows(over), [alice, bob], window, paris);

describe("recapWindowOf", () => {
  it("is the last complete Monday-to-Sunday week, in the couple's offset", () => {
    expect(window.week).toEqual({ first: "2026-12-21", last: "2026-12-27" });
    expect(window.from).toBe(monday);
    expect(window.until).toBe(monday + 7 * day);
    expect(window.since).toBe(monday - 14 * day);
  });

  it("on a Monday just after midnight, is the week that just ended", () => {
    const justAfter = recapWindowOf(monday + 7 * day + 60_000, paris);
    expect(justAfter.week.first).toBe("2026-12-21");
  });

  it("on a Sunday just before midnight, is still the week before", () => {
    const sunday = recapWindowOf(monday + 14 * day - 60_000, paris);
    expect(sunday.week.first).toBe("2026-12-21");
  });

  it("follows the offset: Monday 00:30 in Paris is still Sunday in UTC", () => {
    const halfPast = monday + 7 * day + 30 * 60_000;
    expect(recapWindowOf(halfPast, paris).week.first).toBe("2026-12-21");
    expect(recapWindowOf(halfPast, 0).week.first).toBe("2026-12-14");
  });
});

describe("recapTallyOf", () => {
  it("counts notes by kind, care and pieces for the pair together", () => {
    const at = monday + day + 10 * hour;
    const result = tally({
      activity: [
        note(at, alice, "Drawing"),
        note(at, bob, "Drawing"),
        note(at, bob, "Photo"),
        note(at, alice, "Text"),
        row(at, by(alice), { _tag: "CatFed", grams: 40 }),
        row(at, by(bob), { _tag: "CatPetted" }),
        row(at, by(bob), { _tag: "CatPlayed" }),
        row(at, by(alice), { _tag: "Purchased", items: ["mouse", "yarn"], coins: 105 }),
      ],
    });
    expect(result.counts).toEqual({
      drawings: 2,
      photos: 1,
      words: 1,
      games: 0,
      care: 3,
      pieces: 2,
      daysTogether: 1,
    });
    expect(result.moments).toBe(8);
  });

  it("leaves out what the cat or the App Store did, and rows outside the week", () => {
    const result = tally({
      activity: [
        row(monday + hour, { _tag: "Cat" }, { _tag: "CatSlept" }),
        row(monday + hour, { _tag: "Store" }, { _tag: "GiftClaimed", coins: 2 }),
        note(monday - hour, alice, "Text"),
        note(monday + 7 * day, alice, "Text"),
      ],
    });
    expect(result.moments).toBe(0);
    expect(result.counts.words).toBe(0);
  });

  it("counts games from the cat, Mischief, Who knows who and turn games, most first", () => {
    const at = monday + 2 * day + 20 * hour;
    const answer = (member: typeof alice, question: number): RecapGuessAnswer => ({
      day: localDay("2026-12-23"),
      member,
      at: at + question,
    });
    const move = (member: typeof alice, round: string, offset: number): RecapGameMove => ({
      game: "sudoku",
      round,
      member,
      at: at + offset,
    });
    const result = tally({
      activity: [
        row(at, by(alice), { _tag: "CatGamePlayed", game: "draw-guess", score: 3, won: true }),
        row(at, by(bob), { _tag: "CatGamePlayed", game: "draw-guess", score: 3, won: true }),
        row(at, by(bob), { _tag: "MouseFound", spot: "windowSeat", tries: 2, seconds: 40 }),
      ],
      guessAnswers: [answer(alice, 1), answer(alice, 2), answer(bob, 1)],
      gameMoves: [move(alice, "s-1", 1), move(bob, "s-1", 2), move(alice, "s-1", 3)],
    });
    expect(result.games).toEqual([
      { game: "draw-guess", rounds: 2 },
      { game: "mischief", rounds: 1 },
      { game: "sudoku", rounds: 1 },
      { game: "who-knows-who", rounds: 1 },
    ]);
    expect(result.counts.games).toBe(5);
    // Three activity rows, one sitting each at Who knows who, one each at the puzzle.
    expect(result.moments).toBe(7);
  });

  it("does not count a Who knows who round only one partner answered", () => {
    const result = tally({
      guessAnswers: [{ day: localDay("2026-12-22"), member: alice, at: monday + day }],
    });
    expect(result.games).toEqual([]);
    expect(result.moments).toBe(1);
  });

  it("counts a day together only when both partners did something that day", () => {
    const result = tally({
      activity: [
        note(monday + hour, alice, "Text"),
        note(monday + 2 * hour, bob, "Text"),
        note(monday + day + hour, alice, "Text"),
        note(monday + 2 * day + hour, bob, "Text"),
      ],
    });
    expect(result.counts.daysTogether).toBe(1);
  });

  it("puts what was done from 17:00 local on that weekday's evening", () => {
    const thursday = monday + 3 * day;
    const result = tally({
      activity: [
        note(thursday + 17 * hour, alice, "Text"),
        note(thursday + 23 * hour, bob, "Text"),
        note(thursday + 16 * hour, bob, "Text"),
      ],
    });
    expect(result.evenings).toEqual([0, 0, 0, 2, 0, 0, 0]);
  });

  it("counts the notes of each of the two weeks before, the nearer first", () => {
    const result = tally({
      activity: [
        note(monday - day, alice, "Text"),
        note(monday - 2 * day, bob, "Photo"),
        note(monday - 8 * day, alice, "Drawing"),
        row(monday - day, by(alice), { _tag: "CatPetted" }),
      ],
    });
    expect(result.notesBefore).toEqual([2, 1]);
  });
});
