import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { PairReport, pairReport, shortComparison } from "../src/report.ts";
import { alex, sam } from "./answers-fixtures.ts";
import { couplesQuiz } from "./couples-quiz.ts";
import { readBack } from "../src/read-back.ts";

describe("readBack", () => {
  it("reads one person's answers back as the labels they chose, with no score", () => {
    const answers = readBack(couplesQuiz, alex);
    expect(answers).toHaveLength(10);
    expect(answers[0]).toEqual({
      step: "evening",
      topic: "evenings",
      question: "A free evening together. What sounds best?",
      answer: ["Cooking something together"],
    });
    expect(answers.find((a) => a.step === "saturday")?.answer).toEqual([
      "A long walk",
      "A market or a café",
    ]);
    expect(answers.find((a) => a.step === "tidy")?.answer).toEqual([
      "3 of 5 (Lived in to Everything in its place)",
    ]);
  });
});

describe("pairReport", () => {
  const report = pairReport(couplesQuiz, alex, sam);

  it("puts both answers side by side and offers a prompt only where they differ", () => {
    const dinner = report.questions.find((q) => q.step === "dinner");
    expect(dinner).toMatchObject({
      first: ["We cook together"],
      second: ["We take turns"],
      matched: false,
      prompt: "Try the other one's way of doing dinner for a week.",
    });
    expect(report.questions.find((q) => q.step === "evening")?.prompt).toBeNull();
  });

  it("is what the PairReport Schema describes, so the app can decode it", () => {
    const encoded = Schema.encodeSync(PairReport)(report);
    expect(Schema.decodeUnknownSync(PairReport)(encoded)).toEqual(report);
  });

  it("agrees with the short comparison the free pages show", () => {
    expect(shortComparison(couplesQuiz, alex, sam)).toEqual({ matched: 7, total: 10 });
    expect([report.matched, report.total]).toEqual([7, 10]);
  });
});
