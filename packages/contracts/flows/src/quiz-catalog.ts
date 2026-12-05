import { Schema } from "effect";
import couplesQuizJson from "../flows/couples-quiz.json" with { type: "json" };
import homeTogetherQuizJson from "../flows/home-together-quiz.json" with { type: "json" };
import littleThingsQuizJson from "../flows/little-things-quiz.json" with { type: "json" };
import plansAheadQuizJson from "../flows/plans-ahead-quiz.json" with { type: "json" };
import weekendsAwayQuizJson from "../flows/weekends-away-quiz.json" with { type: "json" };
import { Flow } from "./flow.ts";
import { packOfFlow, type PackCopy, type QuizPack } from "./quiz-pack.ts";

const packOf = (json: unknown, copy: PackCopy): QuizPack => {
  const flow = Schema.decodeUnknownSync(Flow)(json);
  const pack = packOfFlow(flow, copy);
  if (pack === undefined) throw new Error(`the ${flow.slug} quiz has no readings or talk lines`);
  return pack;
};

/**
 * The packs the app offers, in order: the first is free to answer, every later one needs Plus,
 * and the reading of each needs Plus (`packAccess`). A bad pack fails at start-up.
 */
export const quizPacks: ReadonlyArray<QuizPack> = [
  packOf(couplesQuizJson, {
    version: 1,
    title: "Couple quiz",
    line: "Ten questions about evenings, weekends, home and plans. See where your answers match.",
  }),
  packOf(weekendsAwayQuizJson, {
    version: 1,
    title: "Weekends away",
    line: "Ten questions about trips for two, from packing to the last evening.",
  }),
  packOf(homeTogetherQuizJson, {
    version: 1,
    title: "Home together",
    line: "Ten questions about the place you share: mornings, chores, guests and quiet.",
  }),
  packOf(plansAheadQuizJson, {
    version: 1,
    title: "Plans ahead",
    line: "Ten questions about the years to come: places, habits and things to try.",
  }),
  packOf(littleThingsQuizJson, {
    version: 1,
    title: "Little things",
    line: "Ten questions about small habits and small kindnesses.",
  }),
];

export const quizPackOf = (slug: string): QuizPack | undefined =>
  quizPacks.find((pack) => pack.slug === slug);
