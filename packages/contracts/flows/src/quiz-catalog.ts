import { Schema } from "effect";
import couplesQuizJson from "../flows/couples-quiz.json" with { type: "json" };
import { Flow } from "./flow.ts";
import { packOfFlow, type QuizPack } from "./quiz-pack.ts";

const couplesPack = packOfFlow(Schema.decodeUnknownSync(Flow)(couplesQuizJson), {
  version: 1,
  title: "Couple quiz",
  line: "Ten questions about evenings, weekends, home and plans. See where your answers match.",
});

/**
 * The packs the app offers, in order: the first is free to answer, every later one needs Plus,
 * and the reading of each needs Plus (`packAccess`). A bad pack fails at start-up.
 */
export const quizPacks: ReadonlyArray<QuizPack> = (() => {
  if (couplesPack === undefined) throw new Error("the couples quiz has no readings or talk lines");
  return [couplesPack];
})();

export const quizPackOf = (slug: string): QuizPack | undefined =>
  quizPacks.find((pack) => pack.slug === slug);
