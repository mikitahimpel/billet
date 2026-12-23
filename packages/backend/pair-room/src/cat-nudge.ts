/**
 * Pure: when the cat nudges a partner who stays away while the other one keeps coming
 * (docs/cat-nudge.md). The Durable Object keeps the state, sets the alarm and sends the push.
 */
import { Effect, Schema } from "effect";
import type { CatEntry } from "@billet/contracts-domain/cat";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";

const hour = 3_600_000;
const day = 24 * hour;

/** Someone who opens the app once a day is not away; only a whole day without it is. */
export const absentAfterMillis = 24 * hour;
/** The push names what the partner did; after two days that is old news, so nothing is sent. */
export const partnerFreshForMillis = 48 * hour;
/** The local hour the first nudge of a day may go: after the morning rush. */
export const firstHour = 10;
/** The local hour from which nothing goes: the evening is the couple's own, the night is sleep. */
export const quietFromHour = 21;
/** At most one a local day. */
export const perDay = 1;
/** Two a week keeps the cat a reminder and not a nag. */
export const perWeek = 2;
const weekMillis = 7 * day;
/** Three nudges in a row with no visit after them mean the partner doesn't want them. */
export const stopAfterUnanswered = 3;

const Count = Schema.Int.check(Schema.isGreaterThanOrEqualTo(0));

export const NudgeMember = Schema.Struct({
  user: UserId,
  /** The last time they had the app open or did something in it; absent until first seen. */
  seenAt: Schema.optionalKey(EpochMillis),
  /** Nudges sent to them within the last week, oldest first. */
  sent: Schema.Array(EpochMillis),
  /** Nudges since their last visit. A visit sets it back to 0. */
  unanswered: Count,
  /** They turned cat nudges off in Settings. */
  off: Schema.Boolean,
});
export type NudgeMember = typeof NudgeMember.Type;

export const CatNudges = Schema.Struct({ members: Schema.Array(NudgeMember) });
export type CatNudges = typeof CatNudges.Type;

export const noNudges: CatNudges = { members: [] };

const fresh = (user: UserId): NudgeMember => ({ user, sent: [], unanswered: 0, off: false });

const memberOf = (state: CatNudges, user: UserId): NudgeMember =>
  state.members.find((member) => member.user === user) ?? fresh(user);

const withMember = (state: CatNudges, member: NudgeMember): CatNudges => ({
  members: [...state.members.filter((other) => other.user !== member.user), member],
});

const lastOf = (sent: ReadonlyArray<number>): number | undefined => sent[sent.length - 1];

/**
 * `user` was in the app at `at`: a nudge sent before it is answered. A partner not seen yet starts
 * being counted from here, so a pair from before nudges existed is not left out forever.
 */
export const seen = (state: CatNudges, members: ReadonlyArray<UserId>, user: UserId, at: number) =>
  members.reduce((next, member) => {
    const current = memberOf(next, member);
    if (member !== user) {
      return current.seenAt === undefined ? withMember(next, { ...current, seenAt: at }) : next;
    }
    const seenAt = Math.max(current.seenAt ?? at, at);
    const last = lastOf(current.sent);
    const answered = last !== undefined && last <= at;
    return withMember(next, { ...current, seenAt, unanswered: answered ? 0 : current.unanswered });
  }, state);

/** How a switch of the nudges ended; the room is opened by the caller and asked again. */
export const CatNudgesSaved = Schema.Literals(["Saved", "NotAMember", "RoomNotOpen"]);
export type CatNudgesSaved = typeof CatNudgesSaved.Type;

export const switched = (state: CatNudges, user: UserId, on: boolean): CatNudges =>
  withMember(state, { ...memberOf(state, user), off: !on });

/** A nudge went to `user` at `at`; sends older than a week are forgotten. */
export const sentTo = (state: CatNudges, user: UserId, at: number): CatNudges => {
  const current = memberOf(state, user);
  const sent = [...current.sent.filter((time) => time > at - weekMillis), at];
  return withMember(state, { ...current, sent, unanswered: current.unanswered + 1 });
};

export type NudgePlan =
  | { readonly _tag: "Send"; readonly to: UserId; readonly from: UserId }
  | { readonly _tag: "Later"; readonly at: number }
  | { readonly _tag: "Idle" };

export interface NudgeRoom {
  readonly members: readonly [UserId, UserId];
  /** The cat's offset: the couple's time zone as the app last told it. */
  readonly utcOffsetSeconds: number;
}

const localMillis = (at: number, offsetSeconds: number) => at + offsetSeconds * 1000;

/** Midnight that starts `at`'s local day, as epoch millis. */
const startOfLocalDay = (at: number, offsetSeconds: number): number => {
  const local = localMillis(at, offsetSeconds);
  return local - (((local % day) + day) % day) - offsetSeconds * 1000;
};

/** `at` itself inside the day's sending hours, else the next time they open. */
export const nextSendable = (at: number, offsetSeconds: number): number => {
  const midnight = startOfLocalDay(at, offsetSeconds);
  const opens = midnight + firstHour * hour;
  const closes = midnight + quietFromHour * hour;
  if (at < opens) return opens;
  if (at < closes) return at;
  return opens + day;
};

/** The earliest the caps let another nudge go to `member`. */
const capsAllowFrom = (member: NudgeMember, offsetSeconds: number): number => {
  const last = lastOf(member.sent);
  const nextDay = last === undefined ? 0 : startOfLocalDay(last, offsetSeconds) + perDay * day;
  const recent = member.sent.slice(-perWeek);
  const weekFull = recent.length >= perWeek;
  const weekFrees = weekFull ? (recent[0] ?? 0) + weekMillis : 0;
  return Math.max(nextDay, weekFrees);
};

/** When `to` should hear from the cat about `from`, or undefined while they should not. */
const dueFor = (
  to: NudgeMember,
  from: NudgeMember,
  room: NudgeRoom,
  now: number,
): number | undefined => {
  if (to.off || to.unanswered >= stopAfterUnanswered) return undefined;
  if (to.seenAt === undefined || from.seenAt === undefined) return undefined;
  // The partner came after `to` left, and did so again since the last nudge.
  if (from.seenAt <= to.seenAt) return undefined;
  const last = lastOf(to.sent);
  if (last !== undefined && from.seenAt <= last) return undefined;
  const earliest = Math.max(
    to.seenAt + absentAfterMillis,
    capsAllowFrom(to, room.utcOffsetSeconds),
  );
  const at = nextSendable(Math.max(earliest, now), room.utcOffsetSeconds);
  if (at - from.seenAt > partnerFreshForMillis) return undefined;
  return at;
};

/** The next nudge of the room: one to send now, the time one could, or none in sight. */
export const planNudge = (state: CatNudges, room: NudgeRoom, now: number): NudgePlan => {
  const [first, second] = room.members;
  const options = [
    { to: first, from: second },
    { to: second, from: first },
  ].flatMap(({ to, from }) => {
    const at = dueFor(memberOf(state, to), memberOf(state, from), room, now);
    return at === undefined ? [] : [{ to, from, at }];
  });
  const soonest = options.toSorted((a, b) => a.at - b.at)[0];
  if (soonest === undefined) return { _tag: "Idle" };
  if (soonest.at <= now) return { _tag: "Send", to: soonest.to, from: soonest.from };
  return { _tag: "Later", at: soonest.at };
};

/** Whether a nudge planned for `to` at `at` still holds when its push goes out. */
export const stillDue = (state: CatNudges, to: UserId, at: number): boolean => {
  const member = memberOf(state, to);
  return !member.off && (member.seenAt === undefined || member.seenAt < at);
};

/** What the partner did since `to` was last in, most telling first. */
export type NudgeCare = "MouseHidden" | "Note" | "Fed" | "Played" | "Petted" | "Visited";

const careRank: ReadonlyArray<NudgeCare> = [
  "MouseHidden",
  "Note",
  "Fed",
  "Played",
  "Petted",
  "Visited",
];

const careOf = (event: CatEntry["event"]): NudgeCare | undefined => {
  switch (event._tag) {
    case "MouseHidden":
      return "MouseHidden";
    case "NoteShared":
      return "Note";
    case "Fed":
      return "Fed";
    case "Played":
    case "GamePlayed":
      return "Played";
    case "Petted":
      return "Petted";
    case "Watered":
    case "Slept":
    case "Shooed":
    case "MouseFound":
      return undefined;
  }
};

/** The most telling thing `from` did after `since`; a visit when the journal shows nothing. */
export const careSince = (
  entries: ReadonlyArray<CatEntry>,
  from: UserId,
  since: number,
): NudgeCare => {
  const cares = entries.flatMap((entry) => {
    if (entry.by !== from || entry.at <= since) return [];
    const care = careOf(entry.event);
    return care === undefined ? [] : [care];
  });
  return careRank.find((care) => cares.includes(care)) ?? "Visited";
};

const decodeState = Schema.decodeUnknownEffect(CatNudges);

/** A stored state that no longer reads starts over: nudges are a courtesy, never owed. */
export const readNudges = (stored: unknown): Effect.Effect<CatNudges> =>
  stored === undefined
    ? Effect.succeed(noNudges)
    : decodeState(stored).pipe(Effect.orElseSucceed(() => noNudges));
