import type { RecapTally } from "@billet/backend-pair-room/recap";
import type {
  RecapCounts,
  RecapInsight,
  RecapInsights,
  WeeklyRecapResponse,
} from "@billet/contracts-http-api/recap";
import type { RecapPlus } from "./recap-access.ts";

/** Fewer things done together than this, and the week gets no card: a quiet week is not a fault. */
export const recapMinimumMoments = 3;

/** An evening reads as the busiest only with at least this much done in it. */
const busiestEveningMinimum = 3;

/** One round of a game is not a favourite. */
const topGameMinimumRounds = 2;

/** "Your most notes in three weeks" over two or three notes would be noise. */
const mostNotesMinimum = 5;

/** A kind of note is "most" only out of a few. */
const noteKindMinimum = 4;

/** The card shows a few plain lines, never a report. */
export const recapMaxInsights = 3;

const notesOf = (counts: RecapTally["counts"]) => counts.drawings + counts.photos + counts.words;

/** The index of the one largest value, when it is unique; undefined on a tie for first. */
const uniqueTop = (values: ReadonlyArray<number>): number | undefined => {
  const top = Math.max(...values);
  const at = values.indexOf(top);
  return values.lastIndexOf(top) === at ? at : undefined;
};

const busiestEvening = (tally: RecapTally): RecapInsight | undefined => {
  const at = uniqueTop(tally.evenings);
  if (at === undefined || (tally.evenings[at] ?? 0) < busiestEveningMinimum) return undefined;
  return { _tag: "BusiestEvening", weekday: at + 1 };
};

const topGame = (tally: RecapTally): RecapInsight | undefined => {
  const [first, second] = tally.games;
  if (first === undefined || first.rounds < topGameMinimumRounds) return undefined;
  if (second !== undefined && second.rounds === first.rounds) return undefined;
  return { _tag: "TopGame", game: first.game, rounds: first.rounds };
};

/** Only a best: the line is never written when the week has fewer than one before it. */
const mostNotes = (tally: RecapTally): RecapInsight | undefined => {
  const notes = notesOf(tally.counts);
  if (notes < mostNotesMinimum) return undefined;
  if (!tally.notesBefore.every((before) => before < notes)) return undefined;
  return { _tag: "MostNotes", notes };
};

const noteKind = (tally: RecapTally): RecapInsight | undefined => {
  const { drawings, photos, words } = tally.counts;
  const notes = drawings + photos + words;
  if (notes < noteKindMinimum) return undefined;
  const kinds = [
    ["Drawing", drawings],
    ["Photo", photos],
    ["Text", words],
  ] as const;
  const most = kinds.find(([, count]) => count * 2 > notes);
  return most === undefined ? undefined : { _tag: "NoteKind", kind: most[0] };
};

/** Pure. What was clear about the week, in the order the card shows it, at most three. */
export const recapInsightsOf = (tally: RecapTally): ReadonlyArray<RecapInsight> =>
  [busiestEvening(tally), topGame(tally), mostNotes(tally), noteKind(tally)]
    .filter((insight) => insight !== undefined)
    .slice(0, recapMaxInsights);

const insightsFor = (tally: RecapTally, plus: RecapPlus): RecapInsights => {
  switch (plus) {
    case "closed":
      return { _tag: "Closed" };
    case "offered":
      return { _tag: "Offered" };
    case "active":
      return { _tag: "Active", lines: recapInsightsOf(tally) };
  }
};

/**
 * Pure. The card for the week. The insights are worked out only for a pair with Plus: the
 * others get their tag and nothing else.
 */
export const weeklyRecapOf = (
  tally: RecapTally,
  quizzes: number,
  plus: RecapPlus,
): WeeklyRecapResponse => {
  if (tally.moments < recapMinimumMoments) return { _tag: "Quiet", week: tally.week };
  const counts: RecapCounts = { ...tally.counts, quizzes };
  return { _tag: "Ready", week: tally.week, counts, insights: insightsFor(tally, plus) };
};
