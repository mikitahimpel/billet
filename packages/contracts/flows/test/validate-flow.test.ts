import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { Flow } from "../src/flow.ts";
import { validateFlow } from "../src/validate-flow.ts";
import { couplesQuizJson } from "./couples-quiz.ts";

type Json = { steps: Array<Record<string, unknown>> } & Record<string, unknown>;

/** The couples quiz with one change, as JSON, so a test reads as the edit an admin would make. */
const edited = (edit: (flow: Json) => void) => {
  const flow = structuredClone(couplesQuizJson) as Json;
  edit(flow);
  return validateFlow(Schema.decodeUnknownSync(Flow)(flow));
};

const step = (flow: Json, id: string) => {
  const found = flow.steps.find((candidate) => candidate["id"] === id);
  if (found === undefined) throw new Error(`no step ${id}`);
  return found;
};

const rules = (problems: ReturnType<typeof validateFlow>) =>
  problems.map((problem) => problem.rule);

describe("validateFlow", () => {
  it("passes the couples quiz", () => {
    expect(edited(() => {})).toEqual([]);
  });

  it("refuses a way on to a step that is not there, and the steps it cuts off", () => {
    const problems = edited((flow) => {
      step(flow, "evening")["next"] = { _tag: "Go", to: "nowhere" };
    });
    expect(rules(problems)).toContain("unknown-step");
    expect(problems.filter((p) => p.rule === "unreachable").map((p) => p.step)).toContain(
      "quiet-night",
    );
  });

  it("refuses two steps with one id, a missing first step and a loop", () => {
    expect(rules(edited((flow) => void flow.steps.push({ ...step(flow, "tidy") })))).toContain(
      "duplicate-step",
    );
    expect(rules(edited((flow) => void (flow["first"] = "start")))).toContain("first");
    const loop = edited((flow) => {
      step(flow, "awake")["next"] = { _tag: "Go", to: "evening" };
    });
    expect(rules(loop)).toContain("cycle");
  });

  it("refuses a choice with one option, repeated options or limits that cannot be met", () => {
    const one = edited((flow) => {
      step(flow, "evening")["options"] = [{ id: "cook", label: "Cook" }];
    });
    expect(rules(one)).toContain("options");
    const limits = edited((flow) => {
      step(flow, "saturday")["max"] = 9;
    });
    expect(rules(limits)).toContain("choice-limits");
  });

  it("lets a branch read only answers given before it, with options and points that exist", () => {
    const branch = (when: unknown) =>
      edited((flow) => {
        step(flow, "dinner")["next"] = {
          _tag: "Branch",
          rules: [{ when, to: "trip-kind" }],
          otherwise: "tidy",
        };
      });
    expect(branch({ _tag: "Answered", step: "evening", option: "cook" })).toEqual([]);
    expect(branch({ _tag: "Answered", step: "dinner", option: "order" })).toEqual([]);
    expect(
      branch({
        _tag: "All",
        conditions: [
          { _tag: "ScaleAtLeast", step: "quiet-night", value: 4 },
          { _tag: "Any", conditions: [{ _tag: "Answered", step: "saturday", option: "walk" }] },
        ],
      }),
    ).toEqual([]);
    expect(rules(branch({ _tag: "Answered", step: "awake", option: "morning" }))).toEqual([
      "condition",
    ]);
    expect(rules(branch({ _tag: "Answered", step: "evening", option: "dance" }))).toEqual([
      "condition",
    ]);
    expect(rules(branch({ _tag: "ScaleAtLeast", step: "quiet-night", value: 6 }))).toEqual([
      "condition",
    ]);
    expect(rules(branch({ _tag: "ScaleAtLeast", step: "intro", value: 1 }))).toEqual(["condition"]);
  });

  it("makes a checkout land on Success and the skip lead straight to the app or the invite", () => {
    const paid = edited((flow) => {
      step(flow, "paywall")["paid"] = "invite";
    });
    expect(rules(paid)).toContain("paywall-paid");
    const skip = edited((flow) => {
      step(flow, "paywall")["skip"] = { label: "Not now", to: "success" };
    });
    expect(rules(skip)).toContain("paywall-skip");
  });

  it("invites the partner only after every question", () => {
    const early = edited((flow) => {
      step(flow, "intro")["next"] = { _tag: "Go", to: "invite" };
      step(flow, "invite")["next"] = { _tag: "Go", to: "evening" };
      step(flow, "paywall")["skip"] = { label: "Not now", to: "get-the-app" };
      step(flow, "success")["next"] = { _tag: "Go", to: "get-the-app" };
    });
    expect(rules(early)).toContain("invite-order");
  });

  it("asks the age once, after every question and before results, the paywall and the partner", () => {
    const twice = edited((flow) => {
      flow.steps.push({
        _tag: "AgeCheck",
        id: "age-again",
        title: "Again?",
        next: { _tag: "Go", to: "result" },
      });
    });
    expect(rules(twice)).toContain("age-check");
    const none = edited((flow) => {
      flow.steps = flow.steps.filter((candidate) => candidate["id"] !== "age");
      step(flow, "awake")["next"] = { _tag: "Go", to: "result" };
    });
    expect(rules(none)).toEqual(["age-check"]);
    const early = edited((flow) => {
      step(flow, "intro")["next"] = { _tag: "Go", to: "age" };
      step(flow, "age")["next"] = { _tag: "Go", to: "evening" };
      step(flow, "awake")["next"] = { _tag: "Go", to: "result" };
    });
    expect(early.filter((p) => p.rule === "age-check").map((p) => p.step)).toContain("evening");
    const late = edited((flow) => {
      step(flow, "awake")["next"] = { _tag: "Go", to: "result" };
      step(flow, "result")["next"] = { _tag: "Go", to: "age" };
      step(flow, "age")["next"] = { _tag: "Go", to: "paywall" };
    });
    expect(late.filter((p) => p.rule === "age-check").map((p) => p.step)).toEqual(["result"]);
  });

  it("allows only the partner placeholder, and needs the disclaimer's line", () => {
    const placeholder = edited((flow) => {
      step(flow, "intro")["title"] = "Hi {name}, and {partner}";
    });
    expect(placeholder).toEqual([
      expect.objectContaining({
        rule: "placeholder",
        step: "intro",
        message: expect.stringContaining("{name}"),
      }),
    ]);
    expect(rules(edited((flow) => void (flow["disclaimer"] = "Just a game.")))).toEqual([
      "disclaimer",
    ]);
  });
});

describe("Flow", () => {
  it("refuses a topic outside the allowed list, and any age rule but from-16", () => {
    const decode = Schema.decodeUnknownResult(Flow);
    const topic = structuredClone(couplesQuizJson) as Json;
    step(topic, "evening")["topic"] = "health";
    expect(decode(topic)._tag).toBe("Failure");
    const age = { ...(structuredClone(couplesQuizJson) as Json), ageRule: "from-13" };
    expect(decode(age)._tag).toBe("Failure");
  });
});
