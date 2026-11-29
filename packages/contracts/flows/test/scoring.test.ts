import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { Answer, Answers } from "../src/answers.ts";
import { Step } from "../src/flow.ts";
import { answersMatch, compareAnswers, nextStep } from "../src/scoring.ts";
import { alex, sam, samSkipped } from "./answers-fixtures.ts";
import { couplesQuiz } from "./couples-quiz.ts";

const scoring = couplesQuiz.scoring;
const answer = Schema.decodeUnknownSync(Answer);
const single = (option: string) => answer({ _tag: "Single", option });
const multi = (...options: Array<string>) => answer({ _tag: "Multi", options });
const scale = (value: number) => answer({ _tag: "Scale", value });

describe("answersMatch", () => {
  it("matches singles on the same option and scales within one point", () => {
    expect(answersMatch(single("cook"), single("cook"), scoring)).toBe(true);
    expect(answersMatch(single("cook"), single("film"), scoring)).toBe(false);
    expect(answersMatch(scale(3), scale(4), scoring)).toBe(true);
    expect(answersMatch(scale(2), scale(4), scoring)).toBe(false);
    expect(answersMatch(scale(3), scale(4), { ...scoring, scaleWithin: 0 })).toBe(false);
  });

  it("matches multis on the shared options asked for, or all of the shorter pick", () => {
    const two = { ...scoring, multiChoiceShared: 2 };
    expect(answersMatch(multi("walk", "trip"), multi("walk", "museum"), scoring)).toBe(true);
    expect(answersMatch(multi("walk", "trip"), multi("walk", "museum"), two)).toBe(false);
    expect(answersMatch(multi("walk"), multi("walk", "museum"), two)).toBe(true);
    expect(answersMatch(multi("trip"), multi("walk"), scoring)).toBe(false);
  });

  it("never matches answers of different kinds", () => {
    expect(answersMatch(scale(1), single("cook"), scoring)).toBe(false);
  });
});

describe("compareAnswers", () => {
  it("counts the couples quiz's fixed pair, overall and per topic", () => {
    const comparison = compareAnswers(couplesQuiz, alex, sam);
    expect([comparison.matched, comparison.total]).toEqual([7, 10]);
    expect(comparison.topics).toEqual([
      { topic: "evenings", matched: 2, total: 2 },
      { topic: "weekends", matched: 1, total: 2 },
      { topic: "home", matched: 1, total: 2 },
      { topic: "plans", matched: 2, total: 2 },
      { topic: "little-things", matched: 1, total: 2 },
    ]);
  });

  it("is the same either way round", () => {
    const there = compareAnswers(couplesQuiz, alex, sam);
    const back = compareAnswers(couplesQuiz, sam, alex);
    expect([back.matched, back.total, back.topics]).toEqual([
      there.matched,
      there.total,
      there.topics,
    ]);
  });

  it("leaves out questions one of them skipped, and answers that do not fit", () => {
    expect(compareAnswers(couplesQuiz, alex, samSkipped).total).toBe(8);
    const offScale = Schema.decodeUnknownSync(Answers)({
      ...Schema.encodeSync(Answers)(sam),
      tidy: { _tag: "Scale", value: 9 },
    });
    expect(compareAnswers(couplesQuiz, alex, offScale).total).toBe(9);
    const unknownOption = Schema.decodeUnknownSync(Answers)({
      ...Schema.encodeSync(Answers)(sam),
      evening: { _tag: "Single", option: "dance" },
    });
    expect(compareAnswers(couplesQuiz, alex, unknownOption).total).toBe(9);
  });
});

describe("nextStep", () => {
  it("takes the first rule that holds, else the otherwise", () => {
    const fork = Schema.decodeUnknownSync(Step)({
      _tag: "Info",
      id: "fork",
      title: "A fork",
      body: "Where next",
      next: {
        _tag: "Branch",
        rules: [
          { when: { _tag: "ScaleAtLeast", step: "quiet-night", value: 4 }, to: "a" },
          { when: { _tag: "Answered", step: "evening", option: "cook" }, to: "b" },
        ],
        otherwise: "c",
      },
    });
    expect(nextStep(fork, alex)).toBe("a");
    expect(nextStep(fork, Schema.decodeUnknownSync(Answers)({ evening: single("cook") }))).toBe(
      "b",
    );
    expect(nextStep(fork, {})).toBe("c");
  });
});
