import { Schema } from "effect";
import { type CatEvent, MouseLine, MouseSpotId } from "@billet/contracts-domain/cat";
import { EpochMillis, IdempotencyKey, NoteId, UserId } from "@billet/contracts-domain/ids";
import { RoutineSteps } from "@billet/contracts-domain/school";
import { StoryId, StoryMarkKind } from "@billet/contracts-domain/story";
import { NoteText } from "@billet/contracts-domain/note";
import { freeInk } from "@billet/contracts-domain/inks";
import type { Note } from "@billet/contracts-domain/note";
import type { Reaction } from "@billet/contracts-domain/reaction";
import type { RecordCatEventRequest } from "@billet/contracts-http-api/cat";
import type { SendNoteRequest } from "@billet/contracts-http-api/note";
import type { ReactRequest } from "@billet/contracts-http-api/reaction";
import { demoBotReplies } from "./demo-bot-replies.ts";

const second = 1000;
const minute = 60 * second;
const hour = 60 * minute;

/** The bot never acts twice within this many milliseconds, however much is due. */
export const demoBotMinGapMs = minute;
/** Photos waiting for a reaction; more in the meantime go unanswered. */
const maxPendingReactions = 3;

/** Plays waiting at once; a burst of the owner's moves past this is not answered. */
const maxPendingPlays = 8;

const decodeKey = Schema.decodeSync(IdempotencyKey);
const decodeSpot = Schema.decodeSync(MouseSpotId);
const decodeLine = Schema.decodeSync(MouseLine);

/**
 * The spots an unfurnished living room offers to hide at (the bowl is not among them) and the
 * bedroom's own pieces; the ones a pair adds with furniture are the phone's to know, so the bot
 * never hides there. The phone offers a hidden spot's chip even when its piece was put away.
 */
const mouseSpots = [
  "home",
  "tree",
  "sill",
  "ball",
  "basket",
  "bed",
  "nightstand",
  "rug",
  "slippers",
].map((spot) => decodeSpot(spot)) as [MouseSpotId, ...Array<MouseSpotId>];
const mouseLines = [
  "No peeking!",
  "Good luck, detective",
  "Warm or cold? Keep looking.",
  "You'll never guess",
].map((line) => decodeLine(line)) as [MouseLine, ...Array<MouseLine>];

/** What the bot does in a game mode, in answer to the owner (`docs/mischief.md`, `docs/secret-life.md`,
 * `docs/cat-school.md`). */
export const DemoBotPlay = Schema.TaggedUnion({
  FindMouse: {
    hidden: IdempotencyKey,
    spot: MouseSpotId,
    tries: Schema.Int,
    seconds: Schema.Int,
  },
  HideMouse: {},
  MarkStory: { episode: StoryId, kind: StoryMarkKind, ref: StoryId },
  SendRoutine: { steps: RoutineSteps },
});
export type DemoBotPlay = typeof DemoBotPlay.Type;

const PlannedPlay = Schema.Struct({ at: EpochMillis, play: DemoBotPlay });
type PlannedPlay = typeof PlannedPlay.Type;

/** A demo bot's plan, in epoch ms; `draws` counts numbers taken from `seed`, so replays match. */
export const DemoBotState = Schema.Struct({
  bot: UserId,
  owner: UserId,
  seed: Schema.Int,
  draws: Schema.Int,
  lastActionAt: Schema.optional(EpochMillis),
  /** When the bot answers the owner's last unanswered text note. */
  replyAt: Schema.optional(EpochMillis),
  /** Owner photos the bot will react to, oldest first. */
  reactions: Schema.Array(Schema.Struct({ note: NoteId, at: EpochMillis })),
  catAt: EpochMillis,
  giftAt: EpochMillis,
  /** When the bot plays its part of today's Who knows who round, after the owner played theirs. */
  guessAt: Schema.optional(EpochMillis),
  /** Notes the bot sends one by one from `welcomeAt` on, without the minute's rest between them. */
  welcome: Schema.optional(Schema.Array(NoteText)),
  welcomeAt: Schema.optional(EpochMillis),
  /** Its moves in the game modes, soonest first. */
  plays: Schema.optional(Schema.Array(PlannedPlay)),
});
export type DemoBotState = typeof DemoBotState.Type;

/** What the bot does, as the request a phone would send for it. */
export type DemoBotAction =
  | { readonly _tag: "SendNote"; readonly request: SendNoteRequest }
  | { readonly _tag: "React"; readonly request: ReactRequest }
  | { readonly _tag: "RecordCatEvent"; readonly request: RecordCatEventRequest }
  | { readonly _tag: "OpenGift" }
  /** Answers every question of today's round the bot has not answered, the `n`th with `options[n]`. */
  | { readonly _tag: "PlayGuess"; readonly options: ReadonlyArray<number> }
  | {
      readonly _tag: "MarkStory";
      readonly episode: StoryId;
      readonly kind: StoryMarkKind;
      readonly ref: StoryId;
    }
  | { readonly _tag: "SendRoutine"; readonly steps: RoutineSteps };

/** A 32-bit seed from the bot's id (FNV-1a), so a bot keeps its habits across restarts. */
export const seedOf = (bot: string): number => {
  let hash = 0x811c9dc5;
  for (let i = 0; i < bot.length; i += 1) {
    hash ^= bot.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return hash >>> 0;
};

/** The `n`th 32-bit number of `seed`'s stream (a SplitMix32 step), independent of the others. */
const randomAt = (seed: number, n: number): number => {
  let z = (seed + Math.imul(n + 1, 0x9e3779b9)) >>> 0;
  z = Math.imul(z ^ (z >>> 16), 0x85ebca6b);
  z = Math.imul(z ^ (z >>> 13), 0xc2b2ae35);
  return (z ^ (z >>> 16)) >>> 0;
};

/** Takes numbers off a seed's stream from `draws` on; `drawn` is the count after them. */
const drawer = (seed: number, draws: number) => {
  let next = draws;
  const word = () => randomAt(seed, next++);
  const unit = () => word() / 0x1_0000_0000;
  const between = (low: number, high: number) => Math.floor(low + unit() * (high - low + 1));
  return {
    unit,
    between,
    pick: <A>(choices: readonly [A, ...ReadonlyArray<A>]): A =>
      choices[between(0, choices.length - 1)] ?? choices[0],
    key: () => {
      const hex = [word(), word(), word(), word()]
        .map((n) => n.toString(16).padStart(8, "0"))
        .join("");
      const groups = [
        [0, 8],
        [8, 12],
        [12, 16],
        [16, 20],
        [20, 32],
      ] as const;
      return decodeKey(groups.map(([from, to]) => hex.slice(from, to)).join("-"));
    },
    drawn: () => next,
  };
};
type Drawer = ReturnType<typeof drawer>;

/** The bot as it joins: it looks in on the cat a minute or two in, and opens a gift soon after. */
export const startDemoBot = (
  bot: UserId,
  owner: UserId,
  now: number,
  welcome: ReadonlyArray<NoteText> = [],
): DemoBotState => {
  const seed = seedOf(bot);
  const draw = drawer(seed, 0);
  const catAt = now + draw.between(1 * minute, 3 * minute);
  const giftAt = now + draw.between(5 * minute, 15 * minute);
  const state: DemoBotState = {
    bot,
    owner,
    seed,
    draws: draw.drawn(),
    reactions: [],
    catAt,
    giftAt,
  };
  return welcome.length === 0 ? state : { ...state, welcome, welcomeAt: now + 2 * second };
};

/**
 * Plans a reply 5-30 s after an owner's text (one per burst) and a reaction 10-60 s after a photo.
 */
export const noteSeen = (state: DemoBotState, note: Note, now: number): DemoBotState => {
  if (note.author !== state.owner) return state;
  const draw = drawer(state.seed, state.draws);
  switch (note._tag) {
    case "Text": {
      if (state.replyAt !== undefined) return state;
      const replyAt = now + draw.between(5 * second, 30 * second);
      return { ...state, replyAt, draws: draw.drawn() };
    }
    case "Photo": {
      if (state.reactions.length >= maxPendingReactions) return state;
      const at = now + draw.between(10 * second, 60 * second);
      return {
        ...state,
        reactions: [...state.reactions, { note: note.id, at }],
        draws: draw.drawn(),
      };
    }
    case "Drawing":
      return state;
  }
};

/** An owner's Who knows who answer makes the bot play its part 10 to 40 seconds later, once. */
export const guessSeen = (state: DemoBotState, by: UserId, now: number): DemoBotState => {
  if (by !== state.owner || state.guessAt !== undefined) return state;
  const draw = drawer(state.seed, state.draws);
  return { ...state, guessAt: now + draw.between(10 * second, 40 * second), draws: draw.drawn() };
};

const plan = (state: DemoBotState, at: number, play: DemoBotPlay): ReadonlyArray<PlannedPlay> => {
  const plays = state.plays ?? [];
  if (plays.length >= maxPendingPlays) return plays;
  return [...plays, { at, play }].toSorted((a, b) => a.at - b.at);
};

/**
 * Hide and seek: an owner's hide is found 30 to 90 seconds later in a few tries, and the bot
 * hides one back a minute or two after that; when the owner finds the bot's mouse, it hides
 * another a few minutes later. A newer hide replaces the one the bot was about to find.
 */
export const catEntrySeen = (
  state: DemoBotState,
  by: UserId,
  id: IdempotencyKey,
  event: CatEvent,
  now: number,
): DemoBotState => {
  if (by !== state.owner) return state;
  const draw = drawer(state.seed, state.draws);
  switch (event._tag) {
    case "MouseHidden": {
      const findIn = draw.between(30 * second, 90 * second);
      const find: DemoBotPlay = {
        _tag: "FindMouse",
        hidden: id,
        spot: event.spot,
        tries: draw.between(1, 4),
        seconds: Math.round(findIn / second),
      };
      const others = (state.plays ?? []).filter((p) => p.play._tag !== "FindMouse");
      const found = plan({ ...state, plays: others }, now + findIn, find);
      const hidesBack = (state.plays ?? []).some((p) => p.play._tag === "HideMouse");
      const plays = hidesBack
        ? found
        : plan({ ...state, plays: found }, now + findIn + draw.between(1 * minute, 2 * minute), {
            _tag: "HideMouse",
          });
      return { ...state, plays, draws: draw.drawn() };
    }
    case "MouseFound": {
      if ((state.plays ?? []).some((p) => p.play._tag === "HideMouse")) return state;
      const plays = plan(state, now + draw.between(2 * minute, 4 * minute), { _tag: "HideMouse" });
      return { ...state, plays, draws: draw.drawn() };
    }
    case "Fed":
    case "Petted":
    case "Played":
    case "Watered":
    case "NoteShared":
    case "GamePlayed":
    case "Slept":
    case "Shooed":
      return state;
  }
};

/**
 * The mystery: the bot finds the clue the owner just found, and names the same suspect, 20 to 60
 * seconds later and in the owner's order. The ending is each partner's own to open, so it is not echoed.
 */
export const storyMarkSeen = (
  state: DemoBotState,
  by: UserId,
  mark: { readonly episode: StoryId; readonly kind: StoryMarkKind; readonly ref: StoryId },
  now: number,
): DemoBotState => {
  if (by !== state.owner || (mark.kind === "found" && mark.ref === "ending")) return state;
  const draw = drawer(state.seed, state.draws);
  // A clue is found before the suspect is named: the bot answers in the owner's order.
  const lastMark = Math.max(
    0,
    ...(state.plays ?? []).filter((p) => p.play._tag === "MarkStory").map((p) => p.at),
  );
  const at = Math.max(now + draw.between(20 * second, 60 * second), lastMark + second);
  const plays = plan(state, at, { _tag: "MarkStory", ...mark });
  return { ...state, plays, draws: draw.drawn() };
};

/** Tricks: the owner's routine gets one back 30 to 90 seconds later, the same tricks backwards. */
export const routineSeen = (
  state: DemoBotState,
  by: UserId,
  steps: RoutineSteps,
  now: number,
): DemoBotState => {
  if (by !== state.owner) return state;
  const draw = drawer(state.seed, state.draws);
  const others = (state.plays ?? []).filter((p) => p.play._tag !== "SendRoutine");
  const plays = plan({ ...state, plays: others }, now + draw.between(30 * second, 90 * second), {
    _tag: "SendRoutine",
    steps: steps.toReversed(),
  });
  return { ...state, plays, draws: draw.drawn() };
};

/** Every few hours: mostly a pet, sometimes a small meal. */
const catEvent = (draw: Drawer): CatEvent =>
  draw.unit() < 0.3 ? { _tag: "Fed", grams: draw.between(20, 60) } : { _tag: "Petted" };

const reactionOf = (draw: Drawer): Reaction =>
  draw.pick<Reaction>(["heart", "heart", "heart", "laugh", "wow", "fire"]);

type Plan = "welcome" | "reply" | "react" | "cat" | "gift" | "guess" | "play";

const planned = (state: DemoBotState): ReadonlyArray<readonly [Plan, number]> => {
  const [photo] = state.reactions;
  const [play] = state.plays ?? [];
  return [
    ...(play === undefined ? [] : [["play", play.at] as const]),
    ...(state.welcomeAt === undefined || (state.welcome ?? []).length === 0
      ? []
      : [["welcome", state.welcomeAt] as const]),
    ...(state.replyAt === undefined ? [] : [["reply", state.replyAt] as const]),
    ...(photo === undefined ? [] : [["react", photo.at] as const]),
    ...(state.guessAt === undefined ? [] : [["guess", state.guessAt] as const]),
    ["cat", state.catAt],
    ["gift", state.giftAt],
  ];
};

/** When the bot next has something to do: never sooner than a minute after its last action. */
export const nextWakeAt = (state: DemoBotState): number => {
  const earliest = Math.min(...planned(state).map(([, at]) => at));
  if (state.welcomeAt !== undefined && earliest === state.welcomeAt) return earliest;
  return state.lastActionAt === undefined
    ? earliest
    : Math.max(earliest, state.lastActionAt + demoBotMinGapMs);
};

/**
 * The earliest due action. It leaves the plan even when the room refuses it, so it never loops.
 */
export const demoBotStep = (
  state: DemoBotState,
  now: number,
): { readonly action: DemoBotAction | undefined; readonly state: DemoBotState } => {
  const resting = state.lastActionAt !== undefined && now < state.lastActionAt + demoBotMinGapMs;
  const due = planned(state)
    .filter(([, at]) => at <= now)
    .toSorted(([, a], [, b]) => a - b)[0];
  if (due === undefined || (resting && due[0] !== "welcome")) return { action: undefined, state };

  const draw = drawer(state.seed, state.draws);
  const acted = (change: Partial<DemoBotState>): DemoBotState => ({
    ...state,
    ...change,
    lastActionAt: now,
    draws: draw.drawn(),
  });
  switch (due[0]) {
    case "welcome": {
      const [text, ...rest] = state.welcome ?? [];
      if (text === undefined) return { action: undefined, state };
      const request: SendNoteRequest = { _tag: "Text", key: draw.key(), text, ink: freeInk };
      const change =
        rest.length === 0
          ? { welcome: undefined, welcomeAt: undefined }
          : { welcome: rest, welcomeAt: now + 3 * second };
      return { action: { _tag: "SendNote", request }, state: acted(change) };
    }
    case "reply": {
      const request: SendNoteRequest = {
        _tag: "Text",
        key: draw.key(),
        text: draw.pick(demoBotReplies),
        ink: freeInk,
      };
      return { action: { _tag: "SendNote", request }, state: acted({ replyAt: undefined }) };
    }
    case "react": {
      const [photo, ...others] = state.reactions;
      if (photo === undefined) return { action: undefined, state };
      const request: ReactRequest = { note: photo.note, reaction: reactionOf(draw) };
      return { action: { _tag: "React", request }, state: acted({ reactions: others }) };
    }
    case "cat": {
      const request: RecordCatEventRequest = { id: draw.key(), event: catEvent(draw) };
      const catAt = now + draw.between(2 * hour, 5 * hour);
      return { action: { _tag: "RecordCatEvent", request }, state: acted({ catAt }) };
    }
    case "gift": {
      const giftAt = now + draw.between(22 * hour, 26 * hour);
      return { action: { _tag: "OpenGift" }, state: acted({ giftAt }) };
    }
    case "guess": {
      const options = Array.from({ length: 5 }, () => draw.between(0, 3));
      return { action: { _tag: "PlayGuess", options }, state: acted({ guessAt: undefined }) };
    }
    case "play": {
      const [next, ...rest] = state.plays ?? [];
      if (next === undefined) return { action: undefined, state };
      const plays = rest.length === 0 ? undefined : rest;
      return { action: playAction(next.play, draw), state: acted({ plays }) };
    }
  }
};

const playAction = (play: DemoBotPlay, draw: Drawer): DemoBotAction => {
  switch (play._tag) {
    case "FindMouse": {
      const event: CatEvent = {
        _tag: "MouseFound",
        hidden: play.hidden,
        spot: play.spot,
        tries: play.tries,
        seconds: play.seconds,
      };
      return { _tag: "RecordCatEvent", request: { id: draw.key(), event } };
    }
    case "HideMouse": {
      const event: CatEvent = {
        _tag: "MouseHidden",
        spot: draw.pick(mouseSpots),
        line: draw.pick(mouseLines),
      };
      return { _tag: "RecordCatEvent", request: { id: draw.key(), event } };
    }
    case "MarkStory":
      return { _tag: "MarkStory", episode: play.episode, kind: play.kind, ref: play.ref };
    case "SendRoutine":
      return { _tag: "SendRoutine", steps: play.steps };
  }
};
