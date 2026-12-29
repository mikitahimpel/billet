import { Schema } from "effect";
import { CatGameId } from "@billet/contracts-domain/cat";
import { LocalDay } from "@billet/contracts-domain/coins";

const Count = Schema.Int.check(Schema.isGreaterThanOrEqualTo(0));

/** The seven days the recap covers, Monday to Sunday in the couple's time zone. */
export const RecapWeek = Schema.Struct({ first: LocalDay, last: LocalDay });
export type RecapWeek = typeof RecapWeek.Type;

/**
 * The pair's totals for the week, never split by partner (docs/weekly-recap.md#kind-rules). A
 * count of 0 is sent as 0 and the app leaves its row out.
 */
export const RecapCounts = Schema.Struct({
  drawings: Count,
  photos: Count,
  words: Count,
  games: Count,
  care: Count,
  pieces: Count,
  daysTogether: Count.check(Schema.isLessThanOrEqualTo(7)),
  quizzes: Count,
});
export type RecapCounts = typeof RecapCounts.Type;

/** ISO weekday: 1 is Monday, 7 is Sunday. */
export const RecapWeekday = Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: 7 }));
export type RecapWeekday = typeof RecapWeekday.Type;

/**
 * One thing noticed about the week, as data: the app writes the line. An app drops a kind it does
 * not know, so a new kind needs no new app.
 */
export const RecapInsight = Schema.TaggedUnion({
  /** One weekday's evening, 17:00 to midnight, had the most done. */
  BusiestEvening: { weekday: RecapWeekday },
  /** The game with the most rounds: an id the app names, as in the Inbox. */
  TopGame: { game: CatGameId, rounds: Count },
  /** More notes than in each of the two weeks before. */
  MostNotes: { notes: Count },
  /** More than half the week's notes were of one kind. */
  NoteKind: { kind: Schema.Literals(["Drawing", "Photo", "Text"]) },
});
export type RecapInsight = typeof RecapInsight.Type;

/** The few insights are Plus; the server decides, and sends lines only to a pair that has it. */
export const RecapInsights = Schema.TaggedUnion({
  /** Plus is not on offer to this caller: the card says nothing about it. */
  Closed: {},
  /** The pair has no Plus: the card offers it with a quiet row. */
  Offered: {},
  /** At most three, in the order to show them; none when nothing was clear. */
  Active: { lines: Schema.Array(RecapInsight) },
});
export type RecapInsights = typeof RecapInsights.Type;

/** `GET /v1/recap`: the last complete week. 404 while `weekly-recap` is off or unpaired. */
export const WeeklyRecapResponse = Schema.TaggedUnion({
  Ready: { week: RecapWeek, counts: RecapCounts, insights: RecapInsights },
  /** Too little was done together to make a card: the app shows none. */
  Quiet: { week: RecapWeek },
});
export type WeeklyRecapResponse = typeof WeeklyRecapResponse.Type;
