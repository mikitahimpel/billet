import { describe, expect, it } from "vitest";
import { recapInsightsOf, weeklyRecapOf } from "../src/recap-insights.ts";
import { sampleTally } from "./samples.ts";

describe("recapInsightsOf", () => {
  it("finds nothing in a week where nothing stands out", () => {
    expect(recapInsightsOf(sampleTally())).toEqual([]);
  });

  it("names the busiest evening only when it is the one top, with at least three things", () => {
    expect(recapInsightsOf(sampleTally({ evenings: [0, 0, 0, 4, 1, 0, 0] }))).toEqual([
      { _tag: "BusiestEvening", weekday: 4 },
    ]);
    expect(recapInsightsOf(sampleTally({ evenings: [0, 0, 0, 4, 4, 0, 0] }))).toEqual([]);
    expect(recapInsightsOf(sampleTally({ evenings: [0, 0, 0, 2, 0, 0, 0] }))).toEqual([]);
  });

  it("names the game played most when one leads with two rounds or more", () => {
    const games = [
      { game: "draw-guess", rounds: 3 },
      { game: "mischief", rounds: 1 },
    ];
    expect(recapInsightsOf(sampleTally({ games }))).toEqual([
      { _tag: "TopGame", game: "draw-guess", rounds: 3 },
    ]);
    const tied = [
      { game: "draw-guess", rounds: 2 },
      { game: "mischief", rounds: 2 },
    ];
    expect(recapInsightsOf(sampleTally({ games: tied }))).toEqual([]);
    expect(recapInsightsOf(sampleTally({ games: [{ game: "laser", rounds: 1 }] }))).toEqual([]);
  });

  it("says a best only when this week beats each week before, never the other way", () => {
    const counts = { drawings: 2, photos: 2, words: 2, games: 0, care: 0, pieces: 0 };
    const best = sampleTally({ counts: { ...counts, daysTogether: 2 }, notesBefore: [5, 4] });
    expect(recapInsightsOf(best)).toEqual([{ _tag: "MostNotes", notes: 6 }]);
    const equal = sampleTally({ counts: { ...counts, daysTogether: 2 }, notesBefore: [6, 1] });
    expect(recapInsightsOf(equal)).toEqual([]);
  });

  it("names how most notes were written when one kind is more than half of four or more", () => {
    const counts = { drawings: 3, photos: 1, words: 0, games: 0, care: 0, pieces: 0 };
    expect(recapInsightsOf(sampleTally({ counts: { ...counts, daysTogether: 1 } }))).toEqual([
      { _tag: "NoteKind", kind: "Drawing" },
    ]);
    const half = { ...counts, drawings: 2, photos: 2, daysTogether: 1 };
    expect(recapInsightsOf(sampleTally({ counts: half }))).toEqual([]);
  });

  it("keeps at most three, in order", () => {
    const tally = sampleTally({
      counts: { drawings: 8, photos: 0, words: 0, games: 4, care: 0, pieces: 0, daysTogether: 4 },
      evenings: [0, 5, 0, 0, 0, 0, 0],
      games: [{ game: "draw-guess", rounds: 4 }],
      notesBefore: [1, 1],
    });
    expect(recapInsightsOf(tally).map(({ _tag }) => _tag)).toEqual([
      "BusiestEvening",
      "TopGame",
      "MostNotes",
    ]);
  });
});

describe("weeklyRecapOf", () => {
  const busy = sampleTally({ evenings: [0, 0, 0, 4, 0, 0, 0] });

  it("gives a quiet week no card", () => {
    expect(weeklyRecapOf(sampleTally({ moments: 2 }), 0, "active")).toEqual({
      _tag: "Quiet",
      week: { first: "2026-12-21", last: "2026-12-27" },
    });
  });

  it("sends the counts to everyone, with the quizzes", () => {
    const recap = weeklyRecapOf(busy, 1, "offered");
    expect(recap._tag === "Ready" && recap.counts.quizzes).toBe(1);
  });

  it("sends insights only to a pair with Plus", () => {
    const lines = [{ _tag: "BusiestEvening", weekday: 4 }];
    expect(weeklyRecapOf(busy, 0, "active")).toMatchObject({
      insights: { _tag: "Active", lines },
    });
    expect(weeklyRecapOf(busy, 0, "offered")).toMatchObject({ insights: { _tag: "Offered" } });
    expect(weeklyRecapOf(busy, 0, "closed")).toMatchObject({ insights: { _tag: "Closed" } });
  });
});
