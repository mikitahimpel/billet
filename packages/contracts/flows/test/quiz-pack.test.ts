import { readFileSync } from "node:fs";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { Flow } from "../src/flow.ts";
import { quizPackOf, quizPacks } from "../src/quiz-catalog.ts";
import {
  packAccess,
  packOfFlow,
  packSummaries,
  PairQuiz,
  pairQuizOf,
  QuizPack,
  Reading,
  reading,
  SideBySide,
  sideBySide,
} from "../src/quiz-pack.ts";
import { validateFlow } from "../src/validate-flow.ts";
import { alex, sam, samSkipped } from "./answers-fixtures.ts";
import { isQuestion } from "../src/steps.ts";
import { couplesQuiz } from "./couples-quiz.ts";

const [couples] = quizPacks;

/** The couples quiz with the talk line of `tidy` taken out. */
const withoutTalk = (): Flow => ({
  ...couplesQuiz,
  steps: couplesQuiz.steps.map((step) => {
    if (step.id !== "tidy" || !isQuestion(step)) return step;
    const { talk: _talk, ...rest } = step;
    return rest;
  }),
});

describe("the quiz catalog", () => {
  it("starts with the couples pack, free to answer, and decodes as a QuizPack", () => {
    expect(couples?.slug).toBe("couples");
    expect(couples?.questions).toHaveLength(10);
    expect(Schema.decodeUnknownSync(QuizPack)(Schema.encodeSync(QuizPack)(couples!))).toEqual(
      couples,
    );
    expect(quizPackOf("couples")).toBe(couples);
    expect(quizPackOf("nope")).toBeUndefined();
  });

  it("holds five packs of ten questions, each a flow with no problems", () => {
    expect(quizPacks.map((pack) => pack.slug)).toEqual([
      "couples",
      "weekends-away",
      "home-together",
      "plans-ahead",
      "little-things",
    ]);
    for (const slug of ["weekends-away", "home-together", "plans-ahead", "little-things"]) {
      const json: unknown = JSON.parse(
        readFileSync(new URL(`../flows/${slug}-quiz.json`, import.meta.url), "utf8"),
      );
      expect(validateFlow(Schema.decodeUnknownSync(Flow)(json))).toEqual([]);
      expect(quizPackOf(slug)?.questions).toHaveLength(10);
    }
    expect(packSummaries(quizPacks).map((summary) => summary.access)).toEqual([
      "free",
      "plus",
      "plus",
      "plus",
      "plus",
    ]);
  });

  it("lets anyone answer the first pack and asks Plus for every later one", () => {
    expect([0, 1, 4].map(packAccess)).toEqual(["free", "plus", "plus"]);
    const summaries = packSummaries([couples!, { ...couples!, slug: couples!.slug }]);
    expect(summaries.map((summary) => summary.access)).toEqual(["free", "plus"]);
    expect(summaries[0]).toMatchObject({ questions: 10, version: 1, title: "Couple quiz" });
  });

  it("shows the app no talk line or idea before the reading", () => {
    const quiz = pairQuizOf(couples!);
    expect(JSON.stringify(Schema.encodeSync(PairQuiz)(quiz))).not.toMatch(/"talk"|"prompt"/);
    expect(quiz.questions.map((question) => question.id)).toEqual(
      couples!.questions.map((question) => question.id),
    );
  });
});

describe("readings in a flow", () => {
  it("are complete in the couples quiz: a talk line on every question, a reading per topic", () => {
    expect(validateFlow(couplesQuiz)).toEqual([]);
    expect(couplesQuiz.readings).toHaveLength(5);
  });

  it("require a talk line on every question", () => {
    const flow = withoutTalk();
    expect(validateFlow(flow).map((problem) => [problem.rule, problem.step])).toEqual([
      ["readings", "tidy"],
    ]);
    expect(packOfFlow(flow, { version: 1, title: "t", line: "l" })).toBeUndefined();
  });

  it("need one reading per topic the questions use, and none for others", () => {
    const [first, ...rest] = couplesQuiz.readings ?? [];
    const missing = validateFlow({ ...couplesQuiz, readings: rest });
    expect(missing.map((problem) => problem.message)).toEqual(["No reading for evenings."]);
    const twice = validateFlow({ ...couplesQuiz, readings: [first!, first!, ...rest] });
    expect(twice.map((problem) => problem.message)).toEqual(["Two readings for evenings."]);
  });

  it("are not asked of an older flow without readings", () => {
    const { readings: _readings, ...older } = withoutTalk();
    expect(validateFlow(older)).toEqual([]);
  });
});

describe("side by side", () => {
  it("lists every question with both answers, from the caller's side", () => {
    const result = sideBySide(couples!, alex, sam);
    expect([result.matched, result.total]).toEqual([7, 10]);
    expect(result.questions).toHaveLength(10);
    expect(result.questions.find((q) => q.step === "dinner")).toEqual({
      step: "dinner",
      topic: "home",
      question: "How does dinner usually happen, ideally?",
      mine: ["We cook together"],
      partner: ["We take turns"],
      matched: false,
    });
    expect(sideBySide(couples!, sam, alex).questions[4]?.mine).toEqual(["We take turns"]);
  });

  it("keeps a skipped question with an empty answer and no match", () => {
    const result = sideBySide(couples!, alex, samSkipped);
    expect(result.total).toBe(8);
    expect(result.questions.find((q) => q.step === "tidy")).toMatchObject({
      partner: [],
      matched: null,
    });
    expect(Schema.decodeUnknownSync(SideBySide)(Schema.encodeSync(SideBySide)(result))).toEqual(
      result,
    );
  });
});

describe("the reading", () => {
  const result = reading(couples!, alex, sam);

  it("gives each theme the line for all, some or none of its questions", () => {
    expect(
      result.themes.map(({ topic, matched, total, line }) => [topic, matched, total, line]),
    ).toEqual([
      ["evenings", 2, 2, "You picture the same kind of evening."],
      ["weekends", 1, 2, "Your weekends overlap in part."],
      ["home", 1, 2, "You run home alike in some ways."],
      ["plans", 2, 2, "You'd plan a trip the same way."],
      ["little-things", 1, 2, "Some of the small things land the same."],
    ]);
  });

  it("offers a talk line and an idea only where the answers differ", () => {
    expect(result.differences.map((difference) => difference.step)).toEqual([
      "weekend-pace",
      "dinner",
      "small-things",
    ]);
    expect(result.differences[1]).toMatchObject({
      talk: "What did dinner look like at home when you were growing up?",
      idea: "Try the other one's way of doing dinner for a week.",
    });
    expect(Schema.decodeUnknownSync(Reading)(Schema.encodeSync(Reading)(result))).toEqual(result);
  });

  it("uses the none line when no question of a theme matched", () => {
    const apart = { ...sam, tidy: { _tag: "Scale" as const, value: 5 } };
    const home = reading(couples!, alex, apart).themes.find((theme) => theme.topic === "home");
    expect(home?.line).toBe("You run home in different ways. Worth a look.");
  });
});
