import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { IdempotencyKey, MediaKey, NoteId, UserId } from "@billet/contracts-domain/ids";
import { MouseSpotId } from "@billet/contracts-domain/cat";
import { RoutineSteps, TrickId } from "@billet/contracts-domain/school";
import { StoryId } from "@billet/contracts-domain/story";
import { freeInk } from "@billet/contracts-domain/inks";
import { type Note, NoteText } from "@billet/contracts-domain/note";
import { RecordCatEventRequest } from "@billet/contracts-http-api/cat";
import { SendNoteRequest } from "@billet/contracts-http-api/note";
import { ReactRequest } from "@billet/contracts-http-api/reaction";
import {
  type DemoBotAction,
  DemoBotState,
  catEntrySeen,
  routineSeen,
  storyMarkSeen,
  demoBotMinGapMs,
  demoBotStep,
  guessSeen,
  nextWakeAt,
  noteSeen,
  seedOf,
  startDemoBot,
} from "../src/demo-bot.ts";
import { demoBotReplies } from "../src/demo-bot-replies.ts";

const user = Schema.decodeSync(UserId);
const noteId = Schema.decodeSync(NoteId);
const owner = user("user-owner");
const bot = user("user-bot");
const t0 = Date.parse("2099-10-31T12:00:00.000Z");
const second = 1000;
const minute = 60 * second;
const hour = 60 * minute;

const text = (id: string, author: UserId, at: number): Note => ({
  _tag: "Text",
  id: noteId(id),
  author,
  sentAt: at,
  text: Schema.decodeSync(NoteText)("hi"),
  ink: freeInk,
});
const photo = (id: string, author: UserId, at: number): Note => ({
  _tag: "Photo",
  id: noteId(id),
  author,
  sentAt: at,
  image: Schema.decodeSync(MediaKey)("pairs/p/notes/n.jpg"),
});

/** Steps the bot at every wake until `until`, as the room's alarm would. */
const run = (start: DemoBotState, until: number) => {
  let state = start;
  const actions: Array<{ at: number; action: DemoBotAction }> = [];
  for (let now = nextWakeAt(state); now <= until; now = nextWakeAt(state)) {
    const step = demoBotStep(state, now);
    if (step.action !== undefined) actions.push({ at: now, action: step.action });
    state = step.state;
  }
  return { state, actions };
};

describe("demo bot", () => {
  it("is seeded by its id, so the same bot plans the same", () => {
    expect(seedOf(bot)).toBe(seedOf(user("user-bot")));
    expect(seedOf(bot)).not.toBe(seedOf(owner));
    expect(startDemoBot(bot, owner, t0)).toEqual(startDemoBot(bot, owner, t0));
  });

  it("sends its welcome notes in seconds, in order, then goes on as any bot", () => {
    const welcome = ["hi there", "the cat misses you"].map((w) => Schema.decodeSync(NoteText)(w));
    const { actions } = run(startDemoBot(bot, owner, t0, welcome), t0 + 20 * minute);
    const sent = actions.flatMap(({ action }) =>
      action._tag === "SendNote" && action.request._tag === "Text" ? [action.request.text] : [],
    );
    expect(sent).toEqual(welcome);
    expect(actions[1]!.at - t0).toBeLessThan(10_000);
    expect(actions.slice(2).map(({ action }) => action._tag)).toEqual([
      "RecordCatEvent",
      "OpenGift",
    ]);
  });

  it("pets or feeds the cat a minute or few after it joins, then opens the gift", () => {
    const { actions } = run(startDemoBot(bot, owner, t0), t0 + 20 * minute);
    expect(actions.map(({ action }) => action._tag)).toEqual(["RecordCatEvent", "OpenGift"]);
    const [cat, gift] = actions;
    expect(cat!.at - t0).toBeGreaterThanOrEqual(1 * minute);
    expect(cat!.at - t0).toBeLessThanOrEqual(3 * minute);
    expect(gift!.at - t0).toBeGreaterThanOrEqual(5 * minute);
    expect(gift!.at - t0).toBeLessThanOrEqual(15 * minute);
    const request = cat!.action._tag === "RecordCatEvent" ? cat!.action.request : undefined;
    expect(Schema.is(RecordCatEventRequest)(request)).toBe(true);
  });

  it("answers an owner's text 5 to 30 seconds later with a canned line", () => {
    const quiet = run(startDemoBot(bot, owner, t0), t0 + hour).state;
    const at = t0 + hour;
    const waiting = noteSeen(quiet, text("n1", owner, at), at);
    expect(waiting.replyAt! - at).toBeGreaterThanOrEqual(5 * second);
    expect(waiting.replyAt! - at).toBeLessThanOrEqual(30 * second);

    const step = demoBotStep(waiting, nextWakeAt(waiting));
    expect(step.action?._tag).toBe("SendNote");
    const request = step.action?._tag === "SendNote" ? step.action.request : undefined;
    expect(Schema.is(SendNoteRequest)(request)).toBe(true);
    expect(request?._tag === "Text" && demoBotReplies.includes(request.text)).toBe(true);
    expect(step.state.replyAt).toBeUndefined();
  });

  it("gives a burst of owner notes one answer, and ignores its own notes", () => {
    const quiet = run(startDemoBot(bot, owner, t0), t0 + hour).state;
    let state = noteSeen(quiet, text("n1", owner, t0 + hour), t0 + hour);
    const replyAt = state.replyAt;
    for (let i = 2; i <= 5; i += 1) {
      state = noteSeen(state, text(`n${i}`, owner, t0 + hour + i * second), t0 + hour + i * second);
    }
    state = noteSeen(state, text("mine", bot, t0 + hour), t0 + hour);
    expect(state.replyAt).toBe(replyAt);
    const { actions } = run(state, t0 + hour + 10 * minute);
    expect(actions.filter(({ action }) => action._tag === "SendNote")).toHaveLength(1);
  });

  it("reacts to an owner's photo 10 to 60 seconds later", () => {
    const quiet = run(startDemoBot(bot, owner, t0), t0 + hour).state;
    const at = t0 + hour;
    const state = noteSeen(quiet, photo("p1", owner, at), at);
    const step = demoBotStep(state, nextWakeAt(state));
    expect(nextWakeAt(state) - at).toBeGreaterThanOrEqual(10 * second);
    expect(nextWakeAt(state) - at).toBeLessThanOrEqual(60 * second);
    const request = step.action?._tag === "React" ? step.action.request : undefined;
    expect(Schema.is(ReactRequest)(request)).toBe(true);
    expect(request?.note).toBe("p1");
    expect(step.state.reactions).toEqual([]);
    expect(noteSeen(quiet, photo("p2", bot, at), at)).toBe(quiet);
  });

  it("never acts twice within a minute, however much is due", () => {
    let state = run(startDemoBot(bot, owner, t0), t0 + hour).state;
    const at = t0 + hour;
    state = noteSeen(state, text("n1", owner, at), at);
    state = noteSeen(state, photo("p1", owner, at), at);
    state = noteSeen(state, photo("p2", owner, at), at);
    const { actions } = run(state, at + 10 * minute);
    expect(actions.map(({ action }) => action._tag)).toEqual(["SendNote", "React", "React"]);
    for (let i = 1; i < actions.length; i += 1) {
      expect(actions[i]!.at - actions[i - 1]!.at).toBeGreaterThanOrEqual(demoBotMinGapMs);
    }
    expect(demoBotStep(state, actions[0]!.at + demoBotMinGapMs - 1).action).toBeDefined();
    const after = demoBotStep(state, actions[0]!.at).state;
    expect(demoBotStep(after, actions[0]!.at + demoBotMinGapMs - 1).action).toBeUndefined();
  });

  it("keeps a gentle pace: the cat every few hours, the gift once a day", () => {
    const { actions } = run(startDemoBot(bot, owner, t0), t0 + 22 * hour);
    const cats = actions.filter(({ action }) => action._tag === "RecordCatEvent");
    const gifts = actions.filter(({ action }) => action._tag === "OpenGift");
    expect(cats.length).toBeGreaterThanOrEqual(4);
    expect(cats.length).toBeLessThanOrEqual(12);
    for (let i = 1; i < cats.length; i += 1) {
      expect(cats[i]!.at - cats[i - 1]!.at).toBeGreaterThanOrEqual(2 * hour);
    }
    expect(gifts).toHaveLength(1);
    const later = run(startDemoBot(bot, owner, t0), t0 + 40 * hour).actions;
    const opened = later.filter(({ action }) => action._tag === "OpenGift").map(({ at }) => at);
    expect(opened).toHaveLength(2);
    expect(opened[1]! - opened[0]!).toBeGreaterThanOrEqual(22 * hour);
    // Every cat event is a fresh id, so each is its own journal entry.
    const ids = cats.map(({ action }) =>
      action._tag === "RecordCatEvent" ? action.request.id : "",
    );
    expect(new Set(ids).size).toBe(ids.length);
  });

  it("survives a round trip through storage", () => {
    const state = noteSeen(startDemoBot(bot, owner, t0), text("n1", owner, t0), t0);
    expect(Schema.decodeUnknownSync(DemoBotState)(structuredClone(state))).toEqual(state);
  });

  it("plays its Who knows who part 10 to 40 seconds after the owner answers, once", () => {
    const quiet = run(startDemoBot(bot, owner, t0), t0 + hour).state;
    const at = t0 + hour;
    const waiting = guessSeen(quiet, owner, at);
    expect(guessSeen(waiting, owner, at + second)).toBe(waiting);
    expect(guessSeen(quiet, bot, at)).toBe(quiet);
    expect(waiting.guessAt! - at).toBeGreaterThanOrEqual(10 * second);
    expect(waiting.guessAt! - at).toBeLessThanOrEqual(40 * second);

    const step = demoBotStep(waiting, nextWakeAt(waiting));
    const options = step.action?._tag === "PlayGuess" ? step.action.options : [];
    expect(options).toHaveLength(5);
    expect(options.every((option) => option >= 0 && option <= 3)).toBe(true);
    expect(step.state.guessAt).toBeUndefined();
  });

  describe("in the game modes", () => {
    const key = Schema.decodeSync(IdempotencyKey)("3f1c2a9e-0b7d-4c55-9e1a-6d2b8f4a7c01");
    const bed = Schema.decodeSync(MouseSpotId)("home");
    const story = Schema.decodeSync(StoryId);
    const quiet = () => run(startDemoBot(bot, owner, t0), t0 + hour).state;
    const hidden = { _tag: "MouseHidden", spot: bed } as const;
    const cat = (action: DemoBotAction | undefined) =>
      action?._tag === "RecordCatEvent" ? action.request.event : undefined;

    it("finds the owner's mouse in a minute or so, then hides one back", () => {
      const at = t0 + hour;
      const seen = catEntrySeen(quiet(), owner, key, hidden, at);
      const { actions } = run(seen, at + 10 * minute);
      const [find, hide] = actions.map((a) => cat(a.action));
      expect(find).toMatchObject({ _tag: "MouseFound", hidden: key, spot: bed });
      expect(actions[0]!.at - at).toBeGreaterThanOrEqual(30 * second);
      expect(actions[0]!.at - at).toBeLessThanOrEqual(2 * minute);
      expect(hide?._tag).toBe("MouseHidden");
      expect(actions[1]!.at - actions[0]!.at).toBeGreaterThanOrEqual(minute);
    });

    it("finds only the newest of two hides, and hides back once", () => {
      const at = t0 + hour;
      const other = Schema.decodeSync(IdempotencyKey)("9a8b7c6d-0b7d-4c55-9e1a-6d2b8f4a7c02");
      const once = catEntrySeen(quiet(), owner, key, hidden, at);
      const twice = catEntrySeen(once, owner, other, hidden, at + second);
      const events = run(twice, at + 10 * minute).actions.map((a) => cat(a.action));
      expect(events.filter((e) => e?._tag === "MouseFound")).toEqual([
        expect.objectContaining({ hidden: other }),
      ]);
      expect(events.filter((e) => e?._tag === "MouseHidden")).toHaveLength(1);
    });

    it("hides another a few minutes after the owner finds its mouse", () => {
      const at = t0 + hour;
      const found = { _tag: "MouseFound", hidden: key, spot: bed, tries: 2, seconds: 40 } as const;
      const seen = catEntrySeen(quiet(), owner, key, found, at);
      const [hide] = run(seen, at + 10 * minute).actions;
      expect(cat(hide?.action)?._tag).toBe("MouseHidden");
      expect(hide!.at - at).toBeGreaterThanOrEqual(2 * minute);
      expect(hide!.at - at).toBeLessThanOrEqual(4 * minute);
    });

    it("ignores its own moves and the owner's other cat events", () => {
      const state = quiet();
      expect(catEntrySeen(state, bot, key, hidden, t0)).toBe(state);
      expect(catEntrySeen(state, owner, key, { _tag: "Petted" }, t0)).toBe(state);
      const mark = { episode: story("fish"), kind: "found", ref: story("sofa") } as const;
      expect(storyMarkSeen(state, bot, mark, t0)).toBe(state);
    });

    it("finds the clue the owner found and names the owner's suspect, but opens no ending", () => {
      const at = t0 + hour;
      const found = { episode: story("fish"), kind: "found", ref: story("sofa") } as const;
      const named = { episode: story("fish"), kind: "named", ref: story("crow") } as const;
      const ending = { episode: story("fish"), kind: "found", ref: story("ending") } as const;
      const state = storyMarkSeen(storyMarkSeen(quiet(), owner, found, at), owner, named, at);
      expect(storyMarkSeen(state, owner, ending, at)).toBe(state);
      const actions = run(state, at + 10 * minute).actions.map((a) => a.action);
      expect(actions).toEqual([
        { _tag: "MarkStory", ...found },
        { _tag: "MarkStory", ...named },
      ]);
    });

    it("sends the owner's routine back, the tricks in the other order", () => {
      const at = t0 + hour;
      const trick = Schema.decodeSync(TrickId);
      const steps = Schema.decodeSync(RoutineSteps)([
        { trick: trick("spin"), landed: true },
        { trick: trick("bow"), landed: false },
        { trick: trick("jump"), landed: true },
      ]);
      const [sent] = run(routineSeen(quiet(), owner, steps, at), at + 10 * minute).actions;
      expect(sent?.action).toEqual({ _tag: "SendRoutine", steps: steps.toReversed() });
      expect(sent!.at - at).toBeGreaterThanOrEqual(30 * second);
      expect(sent!.at - at).toBeLessThanOrEqual(90 * second);
    });

    it("keeps its plays through storage", () => {
      const state = catEntrySeen(quiet(), owner, key, hidden, t0 + hour);
      expect(Schema.decodeUnknownSync(DemoBotState)(structuredClone(state))).toEqual(state);
    });
  });
});
