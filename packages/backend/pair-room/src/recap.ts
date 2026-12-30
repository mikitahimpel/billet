import { Context, type Effect, Schema } from "effect";
import { CatGameId } from "@billet/contracts-domain/cat";
import { type LocalDay, localDayOf } from "@billet/contracts-domain/coins";
import { EpochMillis, type UserId } from "@billet/contracts-domain/ids";
import type { PairGameKind } from "@billet/contracts-domain/pair-game";
import { RecapWeek } from "@billet/contracts-http-api/recap";
import type { ActivityRow } from "./activity.ts";

const dayMillis = 86_400_000;
const weekMillis = 7 * dayMillis;

/** The weeks before the recap's own that a best is measured against (docs/weekly-recap.md). */
export const recapWeeksBefore = 2;

/** An evening starts at 17:00 local and runs to midnight. */
const eveningStartsAtHour = 17;

const decodeGame = Schema.decodeSync(CatGameId);

/** The ids the recap gives games that are not the cat's: Who knows who and Mischief. */
export const whoKnowsGame = decodeGame("who-knows-who");
export const mischiefGame = decodeGame("mischief");

const Count = Schema.Int.check(Schema.isGreaterThanOrEqualTo(0));

/** A recap's week and the stretch read for it, in milliseconds since the epoch. */
export interface RecapWindow {
  readonly week: RecapWeek;
  /** The week's first instant, Monday 00:00 local. */
  readonly from: EpochMillis;
  /** The next Monday 00:00 local: not in the week. */
  readonly until: EpochMillis;
  /** How far back the rows are read: the weeks before, for a best. */
  readonly since: EpochMillis;
}

/** Days since 1970-01-01 (a Thursday) on the local calendar. */
const localDayNumber = (at: number, offsetSeconds: number) =>
  Math.floor((at + offsetSeconds * 1000) / dayMillis);

/** ISO weekday of a local day number: 1 is Monday, 7 is Sunday. */
const weekdayOf = (dayNumber: number) => ((((dayNumber + 3) % 7) + 7) % 7) + 1;

/**
 * Pure. The last complete Monday-to-Sunday week before `at`, in the couple's offset: on a Monday
 * it is the week that ended at midnight.
 */
export const recapWindowOf = (at: EpochMillis, offsetSeconds: number): RecapWindow => {
  const today = localDayNumber(at, offsetSeconds);
  const thisMonday = today - (weekdayOf(today) - 1);
  const offsetMillis = offsetSeconds * 1000;
  const until = thisMonday * dayMillis - offsetMillis;
  const from = until - weekMillis;
  const first = localDayOf(from, offsetSeconds);
  const last = localDayOf(until - 1, offsetSeconds);
  return {
    week: { first, last },
    from,
    until,
    since: from - recapWeeksBefore * weekMillis,
  };
};

/** One Who knows who answer: which round, by whom, when. */
export interface RecapGuessAnswer {
  readonly day: LocalDay;
  readonly member: UserId;
  readonly at: EpochMillis;
}

/** One turn game move, without its board. */
export interface RecapGameMove {
  readonly game: PairGameKind;
  readonly round: string;
  readonly member: UserId;
  readonly at: EpochMillis;
}

/** What the room reads for a recap, each at or after the window's `since`. */
export interface RecapRows {
  readonly activity: ReadonlyArray<ActivityRow>;
  readonly guessAnswers: ReadonlyArray<RecapGuessAnswer>;
  readonly gameMoves: ReadonlyArray<RecapGameMove>;
}

/** The rows a recap reads, from the room's own tables. Failures are defects, as for `RoomStore`. */
export class RecapStore extends Context.Service<
  RecapStore,
  { readonly since: (at: EpochMillis) => Effect.Effect<RecapRows> }
>()("@billet/backend-pair-room/RecapStore") {}

/** The room's part of the recap: counts for the pair together, never per partner. */
export const RecapTally = Schema.Struct({
  week: RecapWeek,
  from: EpochMillis,
  until: EpochMillis,
  counts: Schema.Struct({
    drawings: Count,
    photos: Count,
    words: Count,
    games: Count,
    care: Count,
    pieces: Count,
    daysTogether: Count,
  }),
  /** Things done together in the week; a week with few gets no card. */
  moments: Count,
  /** Things done each evening, Monday first. */
  evenings: Schema.Array(Count),
  /** Rounds of each game played in the week, most first. */
  games: Schema.Array(Schema.Struct({ game: CatGameId, rounds: Count })),
  /** Notes in each of the weeks before, the nearer first. */
  notesBefore: Schema.Array(Count),
});
export type RecapTally = typeof RecapTally.Type;

/** One thing a member did, as the recap counts it: by whom and when. */
interface Moment {
  readonly member: UserId;
  readonly at: number;
}

const inWeek = (window: RecapWindow, at: number) => at >= window.from && at < window.until;

const isNote = (row: ActivityRow) => row.event._tag === "NoteSent";

/** Notes in the week that begins `weeksBack` weeks before the recap's. */
const notesInWeekBefore = (
  rows: ReadonlyArray<ActivityRow>,
  window: RecapWindow,
  weeksBack: number,
) => {
  const from = window.from - weeksBack * weekMillis;
  const until = from + weekMillis;
  return rows.filter((row) => isNote(row) && row.at >= from && row.at < until).length;
};

/** Each Who knows who round both members answered in the week, with its moments. */
const guessRounds = (answers: ReadonlyArray<RecapGuessAnswer>, window: RecapWindow) => {
  const byDay = new Map<string, Array<RecapGuessAnswer>>();
  for (const answer of answers) {
    if (!inWeek(window, answer.at)) continue;
    byDay.set(answer.day, [...(byDay.get(answer.day) ?? []), answer]);
  }
  const rounds = [...byDay.values()].filter(
    (dayAnswers) => new Set(dayAnswers.map(({ member }) => member)).size === 2,
  );
  // One moment per member per round: the round's questions are one sitting.
  const moments = [...byDay.values()].flatMap((dayAnswers) =>
    [...new Map(dayAnswers.map((answer) => [answer.member, answer])).values()].map(
      ({ member, at }) => ({ member, at }),
    ),
  );
  return { rounds: rounds.length, moments };
};

/**
 * Each turn game round with a move in the week, and one moment per member per round per local
 * day: a puzzle takes hundreds of moves, and they are one evening's play.
 */
const gameRounds = (
  moves: ReadonlyArray<RecapGameMove>,
  window: RecapWindow,
  offsetSeconds: number,
) => {
  const rounds = new Map<string, PairGameKind>();
  const moments = new Map<string, Moment>();
  for (const move of moves) {
    if (!inWeek(window, move.at)) continue;
    rounds.set(`${move.game}/${move.round}`, move.game);
    const day = localDayNumber(move.at, offsetSeconds);
    const key = `${move.game}/${move.round}/${move.member}/${day}`;
    if (!moments.has(key)) moments.set(key, { member: move.member, at: move.at });
  }
  return { kinds: [...rounds.values()], moments: [...moments.values()] };
};

const addRound = (rounds: Map<CatGameId, number>, game: CatGameId, count = 1) =>
  rounds.set(game, (rounds.get(game) ?? 0) + count);

/**
 * Pure. The pair's week from the room's rows. Only what a member did counts: the cat's own naps
 * and the App Store's credits are left out.
 */
export const recapTallyOf = (
  rows: RecapRows,
  members: readonly [UserId, UserId],
  window: RecapWindow,
  offsetSeconds: number,
): RecapTally => {
  const counts = { drawings: 0, photos: 0, words: 0, care: 0, pieces: 0 };
  const rounds = new Map<CatGameId, number>();
  const moments: Array<Moment> = [];
  for (const row of rows.activity) {
    if (row.doer._tag !== "Member" || !inWeek(window, row.at)) continue;
    moments.push({ member: row.doer.user, at: row.at });
    const { event } = row;
    switch (event._tag) {
      case "NoteSent":
        if (event.kind === "Drawing") counts.drawings += 1;
        if (event.kind === "Photo") counts.photos += 1;
        if (event.kind === "Text") counts.words += 1;
        break;
      case "CatFed":
      case "CatPetted":
      case "CatPlayed":
        counts.care += 1;
        break;
      case "CatGamePlayed":
        addRound(rounds, event.game);
        break;
      case "MouseFound":
        addRound(rounds, mischiefGame);
        break;
      case "Purchased":
        counts.pieces += event.items.length;
        break;
      default:
        break;
    }
  }
  const guess = guessRounds(rows.guessAnswers, window);
  if (guess.rounds > 0) addRound(rounds, whoKnowsGame, guess.rounds);
  const turns = gameRounds(rows.gameMoves, window, offsetSeconds);
  for (const kind of turns.kinds) addRound(rounds, decodeGame(kind));
  moments.push(...guess.moments, ...turns.moments);

  const evenings = [0, 0, 0, 0, 0, 0, 0];
  const membersByDay = new Map<number, Set<UserId>>();
  for (const moment of moments) {
    const day = localDayNumber(moment.at, offsetSeconds);
    membersByDay.set(day, (membersByDay.get(day) ?? new Set()).add(moment.member));
    const hour = new Date(moment.at + offsetSeconds * 1000).getUTCHours();
    const weekday = weekdayOf(day) - 1;
    if (hour >= eveningStartsAtHour) evenings[weekday] = (evenings[weekday] ?? 0) + 1;
  }
  const daysTogether = [...membersByDay.values()].filter((who) =>
    members.every((member) => who.has(member)),
  ).length;
  const games = [...rounds.entries()]
    .map(([game, played]) => ({ game, rounds: played }))
    .toSorted((a, b) => b.rounds - a.rounds || a.game.localeCompare(b.game));

  return {
    week: window.week,
    from: window.from,
    until: window.until,
    counts: {
      ...counts,
      games: games.reduce((sum, { rounds: played }) => sum + played, 0),
      daysTogether,
    },
    moments: moments.length,
    evenings,
    games,
    notesBefore: Array.from({ length: recapWeeksBefore }, (_, index) =>
      notesInWeekBefore(rows.activity, window, index + 1),
    ),
  };
};
