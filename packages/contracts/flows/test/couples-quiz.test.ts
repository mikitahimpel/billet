import { describe, expect, it } from "vitest";
import { requiredDisclaimer } from "../src/flow.ts";
import { couplesQuiz } from "./couples-quiz.ts";
import { isQuestion, nextSteps } from "../src/steps.ts";

/** Wording the quiz must never use (docs/web-flows.md "What the quiz is, in words"). */
const BANNED = [
  /%/,
  /compatib/i,
  /personality type/i,
  /attachment/i,
  /horoscope|zodiac|star sign|numerolog/i,
  /\b(sex|health|religio|politic|money|debt)/i,
  /only today|hurry|last chance/i,
];

const copyOf = (value: unknown): ReadonlyArray<string> => {
  if (typeof value === "string") return [value];
  if (Array.isArray(value)) return value.flatMap(copyOf);
  if (typeof value === "object" && value !== null) return Object.values(value).flatMap(copyOf);
  return [];
};

describe("the couples quiz", () => {
  it("asks ten questions across every topic", () => {
    const questions = couplesQuiz.steps.filter(isQuestion);
    expect(questions).toHaveLength(10);
    expect(new Set(questions.map((q) => q.topic)).size).toBe(5);
  });

  it("carries the disclaimer and keeps clear of the banned wording", () => {
    expect(couplesQuiz.disclaimer).toContain(requiredDisclaimer);
    const copy = copyOf(couplesQuiz.steps);
    for (const pattern of BANNED) {
      expect(
        copy.filter((text) => pattern.test(text)),
        String(pattern),
      ).toEqual([]);
    }
  });

  it("offers the visible skip, which leads to inviting the partner", () => {
    const paywall = couplesQuiz.steps.find((step) => step._tag === "Paywall");
    expect(paywall && nextSteps(paywall)).toEqual(["success", "invite"]);
    expect(paywall?._tag === "Paywall" && paywall.skip.label).toBe("Not now: get the free app");
  });
});
