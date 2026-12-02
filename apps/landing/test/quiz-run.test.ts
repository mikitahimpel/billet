import type { AgeBand } from "@billet/contracts-flows/age";
import type { Answer } from "@billet/contracts-flows/answers";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json";
import { Flow, type Step } from "@billet/contracts-flows/flow";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import {
  afterStep,
  answer,
  answerAge,
  back,
  fits,
  go,
  landOn,
  type QuizRole,
  type RunState,
  startState,
  stepOf,
} from "../src/quiz/quiz-run";

const flow = Schema.decodeUnknownSync(Flow)(couplesQuiz);

const firstAnswer = (step: Step): Answer | undefined => {
  switch (step._tag) {
    case "SingleChoice":
      return { _tag: "Single", option: step.options[0]!.id };
    case "MultiChoice":
      return { _tag: "Multi", options: step.options.slice(0, step.min).map(({ id }) => id) };
    case "Scale":
      return { _tag: "Scale", value: 1 };
    default:
      return undefined;
  }
};

/** Walks the flow as a visitor who answers every question and skips the paywall. */
const walk = (role: QuizRole, age: AgeBand) => {
  let state: RunState = startState(flow);
  const seen: Array<string> = [];
  for (let hops = 0; hops < flow.steps.length * 2; hops += 1) {
    const screen = state.screen;
    if (screen.kind !== "step") return { seen, end: screen.kind };
    const step = stepOf(flow, screen.id)!;
    seen.push(step._tag);
    const given = firstAnswer(step);
    if (given !== undefined) state = answer(state, step.id, given);
    if (step._tag === "AgeCheck") state = answerAge(flow, role, state, step, age);
    else if (step._tag === "Paywall") state = go(state, landOn(flow, role, state, step.skip.to));
    else if (step._tag === "GetTheApp") return { seen, end: "get-the-app" };
    else state = go(state, afterStep(flow, role, state, step));
  }
  throw new Error("the walk did not end");
};

describe("a run's way through the couples quiz", () => {
  it("shows every step as written before the age answer", () => {
    const state = startState(flow);
    expect(landOn(flow, "first", state, "evening" as Step["id"])).toEqual({
      kind: "step",
      id: "evening",
    });
  });

  it("ends at once under 13 and forgets the answers", () => {
    const { seen, end } = walk("first", "under-13");
    expect(end).toBe("ended");
    expect(seen.at(-1)).toBe("AgeCheck");
    const ageStep = stepOf(flow, "age" as Step["id"])!;
    const evening = stepOf(flow, "evening" as Step["id"])!;
    const answered = answer(startState(flow), evening.id, firstAnswer(evening)!);
    expect(answered.answers).not.toEqual({});
    expect(answerAge(flow, "first", answered, ageStep, "under-13").answers).toEqual({});
  });

  it("passes over the partner step and the paywall for 13 to 15", () => {
    const { seen, end } = walk("first", "13-15");
    expect(end).toBe("get-the-app");
    expect(seen).toContain("Result");
    expect(seen).not.toContain("InvitePartner");
    expect(seen).not.toContain("Paywall");
  });

  it("shows the partner step but no paywall for 16 and 17", () => {
    const { seen } = walk("first", "16-17");
    expect(seen).toContain("InvitePartner");
    expect(seen).not.toContain("Paywall");
    expect(seen).not.toContain("Success");
  });

  it("shows the paywall from 18, and its skip leads on to the partner step", () => {
    const { seen } = walk("first", "18+");
    expect(seen).toContain("Paywall");
    expect(seen).not.toContain("Success");
    expect(seen.indexOf("InvitePartner")).toBeGreaterThan(seen.indexOf("Paywall"));
  });

  it("takes a partner from the age answer to the comparison, or their own answers under 16", () => {
    expect(walk("partner", "18+").end).toBe("compared");
    expect(walk("partner", "16-17").end).toBe("compared");
    expect(walk("partner", "13-15").end).toBe("own-answers");
    expect(walk("partner", "18+").seen).not.toContain("Result");
  });

  it("goes back to the screen before, and stays put on the first", () => {
    const start = startState(flow);
    expect(back(start)).toBe(start);
    const moved = go(start, { kind: "step", id: "evening" as Step["id"] });
    expect(back(moved).screen).toEqual(start.screen);
  });

  it("lets Next through only for an answer that fits its question", () => {
    const multi = flow.steps.find((step) => step._tag === "MultiChoice")!;
    expect(fits(multi, undefined)).toBe(false);
    expect(fits(multi, { _tag: "Multi", options: [] })).toBe(
      multi._tag === "MultiChoice" && multi.min === 0,
    );
    expect(fits(multi, firstAnswer(multi))).toBe(true);
  });
});
