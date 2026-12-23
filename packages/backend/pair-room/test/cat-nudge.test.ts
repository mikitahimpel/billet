import { Effect, Schema } from "effect";
import { describe, expect, it } from "vitest";
import { type CatEntry, CatGameId } from "@billet/contracts-domain/cat";
import { IdempotencyKey, UserId } from "@billet/contracts-domain/ids";
import {
  absentAfterMillis,
  type CatNudges,
  careSince,
  nextSendable,
  noNudges,
  type NudgeRoom,
  partnerFreshForMillis,
  planNudge,
  readNudges,
  seen,
  sentTo,
  stillDue,
  stopAfterUnanswered,
  switched,
} from "../src/cat-nudge.ts";

const user = Schema.decodeSync(UserId);
const ana = user("ana");
const ben = user("ben");
const members = [ana, ben] as const;
const hour = 3_600_000;

/** Berlin in winter: 10:00 local is 09:00 UTC. */
const berlin: NudgeRoom = { members, utcOffsetSeconds: 3600 };
const utc: NudgeRoom = { members, utcOffsetSeconds: 0 };

/** Monday 2026-12-21 at `h` o'clock UTC. */
const monday = (h: number) => Date.UTC(2026, 11, 21) + h * hour;

/** Ben was in at `benAt`, Ana at `anaAt`. */
const visits = (benAt: number, anaAt: number): CatNudges =>
  seen(seen(noNudges, members, ben, benAt), members, ana, anaAt);

describe("nextSendable", () => {
  it("keeps a time inside the day's sending hours", () => {
    expect(nextSendable(monday(14), 0)).toBe(monday(14));
    expect(nextSendable(monday(10), 0)).toBe(monday(10));
  });

  it("moves the night to the next morning at ten, local", () => {
    expect(nextSendable(monday(21), 0)).toBe(monday(24 + 10));
    expect(nextSendable(monday(23.5), 0)).toBe(monday(24 + 10));
    expect(nextSendable(monday(3), 0)).toBe(monday(10));
  });

  it("reads the hours in the couple's time zone", () => {
    // 20:30 UTC is 21:30 in Berlin: night there.
    expect(nextSendable(monday(20.5), 3600)).toBe(monday(24 + 9));
    // 02:00 UTC is 21:00 the day before in New York (UTC-5): night.
    expect(nextSendable(monday(2), -5 * 3600)).toBe(monday(15));
  });
});

describe("planNudge", () => {
  it("nudges the partner who stayed away a day while the other came", () => {
    const state = visits(monday(11), monday(12));
    const due = monday(11) + absentAfterMillis;
    expect(planNudge(state, utc, monday(13))).toEqual({ _tag: "Later", at: due });
    expect(planNudge(state, utc, due)).toEqual({ _tag: "Send", to: ben, from: ana });
  });

  it("does nothing while both come, and nudges only the one who left first", () => {
    expect(planNudge(visits(monday(11), monday(11)), utc, monday(40))).toEqual({ _tag: "Idle" });
    const anaFirst = seen(seen(noNudges, members, ana, monday(10)), members, ben, monday(11));
    expect(planNudge(anaFirst, utc, monday(40))).toEqual({ _tag: "Send", to: ana, from: ben });
  });

  it("waits for the morning when the day is up at night", () => {
    const state = visits(monday(22), monday(23));
    expect(planNudge(state, utc, monday(23))).toEqual({ _tag: "Later", at: monday(24 + 24 + 10) });
    expect(planNudge(state, berlin, monday(23))).toEqual({
      _tag: "Later",
      at: monday(24 + 24 + 9),
    });
  });

  it("gives up when the partner's visit is too old by the time a nudge may go", () => {
    const state = visits(monday(0), monday(1));
    const tooLate = monday(1) + partnerFreshForMillis + hour;
    expect(planNudge(state, utc, tooLate)).toEqual({ _tag: "Idle" });
  });

  it("sends once a local day and only after the partner came again", () => {
    const state = visits(monday(11), monday(12));
    const first = monday(35);
    const after = sentTo(state, ben, first);
    expect(planNudge(after, utc, first + hour)).toEqual({ _tag: "Idle" });
    const anaAgain = seen(after, members, ana, first + hour);
    expect(planNudge(anaAgain, utc, first + hour)).toEqual({ _tag: "Later", at: monday(48 + 10) });
  });

  it("sends at most two a week", () => {
    let state = visits(monday(11), monday(12));
    state = sentTo(state, ben, monday(35));
    state = seen(state, members, ana, monday(40));
    state = sentTo(state, ben, monday(59));
    state = seen(state, members, ana, monday(60));
    // The third may go a week after the first, if Ana's visit is still fresh then.
    expect(planNudge(state, utc, monday(61))).toEqual({ _tag: "Idle" });
    state = seen(state, members, ana, monday(35 + 7 * 24 - 10));
    expect(planNudge(state, utc, monday(61))).toEqual({
      _tag: "Later",
      at: monday(35 + 7 * 24),
    });
  });

  it("stops after unanswered nudges until the partner comes back", () => {
    let state = visits(monday(11), monday(12));
    let at = monday(35);
    for (let sent = 0; sent < stopAfterUnanswered; sent += 1) {
      state = sentTo(state, ben, at);
      state = seen(state, members, ana, at + hour);
      at += 7 * 24 * hour;
    }
    expect(planNudge(state, utc, at)).toEqual({ _tag: "Idle" });
    state = seen(state, members, ben, at);
    state = seen(state, members, ana, at + hour);
    expect(planNudge(state, utc, at + 2 * hour)).toEqual({
      _tag: "Later",
      at: at + absentAfterMillis,
    });
  });

  it("never nudges a partner who turned it off, and does again once on", () => {
    const state = switched(visits(monday(11), monday(12)), ben, false);
    expect(planNudge(state, utc, monday(40))).toEqual({ _tag: "Idle" });
    expect(planNudge(switched(state, ben, true), utc, monday(40))).toEqual({
      _tag: "Send",
      to: ben,
      from: ana,
    });
  });

  it("starts counting a partner never seen from the other's first visit", () => {
    const state = seen(noNudges, members, ana, monday(11));
    expect(state.members.find((member) => member.user === ben)?.seenAt).toBe(monday(11));
    const again = seen(state, members, ana, monday(12));
    expect(planNudge(again, utc, monday(12))).toEqual({ _tag: "Later", at: monday(35) });
  });
});

describe("stillDue", () => {
  it("drops a nudge once its partner came in or turned nudges off", () => {
    const state = visits(monday(9), monday(12));
    expect(stillDue(state, ben, monday(33))).toBe(true);
    expect(stillDue(seen(state, members, ben, monday(34)), ben, monday(33))).toBe(false);
    expect(stillDue(switched(state, ben, false), ben, monday(33))).toBe(false);
  });
});

describe("careSince", () => {
  const key = Schema.decodeSync(IdempotencyKey);
  const entry = (event: CatEntry["event"], at: number, by = ana): CatEntry => ({
    seq: 1,
    id: key(`00000000-0000-4000-8000-${String(at % 1e12).padStart(12, "0")}`),
    by,
    at,
    event,
  });

  it("names the most telling thing the partner did since", () => {
    const entries = [
      entry({ _tag: "Petted" }, monday(10)),
      entry({ _tag: "Fed", grams: 40 }, monday(11)),
    ];
    expect(careSince(entries, ana, monday(9))).toBe("Fed");
    expect(careSince(entries, ana, monday(10))).toBe("Fed");
    expect(careSince(entries, ana, monday(11))).toBe("Visited");
  });

  it("leaves out the absent partner's own care and care that says nothing to them", () => {
    const entries = [
      entry({ _tag: "Fed", grams: 40 }, monday(10), ben),
      entry({ _tag: "Watered" }, monday(10)),
      entry(
        { _tag: "GamePlayed", game: Schema.decodeSync(CatGameId)("chase"), score: 3, won: true },
        monday(11),
      ),
    ];
    expect(careSince(entries, ana, monday(9))).toBe("Played");
  });
});

describe("readNudges", () => {
  it("starts over from nothing or a state that does not read", async () => {
    expect(await Effect.runPromise(readNudges(undefined))).toEqual(noNudges);
    expect(await Effect.runPromise(readNudges({ members: "x" }))).toEqual(noNudges);
    const state = visits(monday(9), monday(12));
    expect(await Effect.runPromise(readNudges(state))).toEqual(state);
  });
});
