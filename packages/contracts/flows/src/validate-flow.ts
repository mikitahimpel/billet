import { type Condition, type Flow, requiredDisclaimer, type Step, type StepId } from "./flow.ts";
import { isQuestion, nextSteps, partnerPlaceholder } from "./steps.ts";

/** The rules a flow must keep beyond its Schema before it can be published. */
export type FlowRule =
  | "first"
  | "duplicate-step"
  | "unknown-step"
  | "unreachable"
  | "cycle"
  | "no-questions"
  | "options"
  | "choice-limits"
  | "condition"
  | "paywall-paid"
  | "paywall-skip"
  | "invite-order"
  | "age-check"
  | "placeholder"
  | "disclaimer"
  | "readings";

export interface FlowProblem {
  readonly rule: FlowRule;
  /** The step the problem is in, or null for the flow as a whole. */
  readonly step: StepId | null;
  readonly message: string;
}

const MIN_OPTIONS = 2;

/** Every string in a value, at any depth. Ids cannot hold braces, so only copy can fail. */
const stringsOf = (value: unknown): ReadonlyArray<string> => {
  if (typeof value === "string") return [value];
  if (Array.isArray(value)) return value.flatMap(stringsOf);
  if (typeof value === "object" && value !== null) return Object.values(value).flatMap(stringsOf);
  return [];
};

const conditionsOf = (step: Step): ReadonlyArray<Condition> => {
  if (step._tag === "Paywall" || step._tag === "GetTheApp" || step.next._tag === "Go") return [];
  const flatten = (condition: Condition): ReadonlyArray<Condition> =>
    condition._tag === "All" || condition._tag === "Any"
      ? condition.conditions.flatMap(flatten)
      : [condition];
  return step.next.rules.flatMap((rule) => flatten(rule.when));
};

interface Graph {
  readonly byId: ReadonlyMap<StepId, Step>;
  /** Every step reachable from a step, the step itself left out unless a cycle returns to it. */
  readonly after: (id: StepId) => ReadonlySet<StepId>;
}

const graphOf = (flow: Flow): Graph => {
  const byId = new Map(flow.steps.map((step) => [step.id, step]));
  const cache = new Map<StepId, ReadonlySet<StepId>>();
  const after = (id: StepId): ReadonlySet<StepId> => {
    const known = cache.get(id);
    if (known !== undefined) return known;
    const seen = new Set<StepId>();
    const start = byId.get(id);
    const queue: Array<StepId> = start === undefined ? [] : [...nextSteps(start)];
    while (queue.length > 0) {
      const next = queue.pop();
      const step = next === undefined ? undefined : byId.get(next);
      if (next === undefined || step === undefined || seen.has(next)) continue;
      seen.add(next);
      queue.push(...nextSteps(step));
    }
    cache.set(id, seen);
    return seen;
  };
  return { byId, after };
};

const structureProblems = (flow: Flow, graph: Graph): ReadonlyArray<FlowProblem> => {
  const problems: Array<FlowProblem> = [];
  const seen = new Set<StepId>();
  for (const step of flow.steps) {
    if (seen.has(step.id)) {
      problems.push({
        rule: "duplicate-step",
        step: step.id,
        message: `Two steps are called ${step.id}.`,
      });
    }
    seen.add(step.id);
    for (const to of nextSteps(step)) {
      if (!graph.byId.has(to)) {
        problems.push({
          rule: "unknown-step",
          step: step.id,
          message: `It leads to ${to}, which is not a step.`,
        });
      }
    }
    if (graph.after(step.id).has(step.id)) {
      problems.push({ rule: "cycle", step: step.id, message: "A run can come back to this step." });
    }
  }
  if (!graph.byId.has(flow.first)) {
    problems.push({
      rule: "first",
      step: null,
      message: `The first step, ${flow.first}, is not a step.`,
    });
    return problems;
  }
  const reachable = new Set([flow.first, ...graph.after(flow.first)]);
  for (const step of flow.steps) {
    if (!reachable.has(step.id)) {
      problems.push({ rule: "unreachable", step: step.id, message: "No run reaches this step." });
    }
  }
  if (!flow.steps.some(isQuestion)) {
    problems.push({
      rule: "no-questions",
      step: null,
      message: "A flow needs a question to compare.",
    });
  }
  return problems;
};

const questionProblems = (step: Step): ReadonlyArray<FlowProblem> => {
  if (step._tag !== "SingleChoice" && step._tag !== "MultiChoice") return [];
  const problems: Array<FlowProblem> = [];
  const ids = step.options.map((option) => option.id);
  if (ids.length < MIN_OPTIONS || new Set(ids).size !== ids.length) {
    problems.push({
      rule: "options",
      step: step.id,
      message: `A choice needs at least ${MIN_OPTIONS} options, each with its own id.`,
    });
  }
  if (
    step._tag === "MultiChoice" &&
    !(step.min >= 1 && step.min <= step.max && step.max <= ids.length)
  ) {
    problems.push({
      rule: "choice-limits",
      step: step.id,
      message: `Pick at least ${step.min} and at most ${step.max} must fit 1 to ${ids.length} options.`,
    });
  }
  return problems;
};

/** A branch reads answers already given: of this step, or of a question a run can pass before it. */
const conditionProblems = (step: Step, graph: Graph): ReadonlyArray<FlowProblem> =>
  conditionsOf(step).flatMap((condition): Array<FlowProblem> => {
    if (condition._tag === "All" || condition._tag === "Any") return [];
    const asked = graph.byId.get(condition.step);
    const problem = (message: string): Array<FlowProblem> => [
      { rule: "condition", step: step.id, message },
    ];
    if (asked === undefined || !isQuestion(asked))
      return problem(`${condition.step} is not a question.`);
    if (asked.id !== step.id && !graph.after(asked.id).has(step.id)) {
      return problem(`${condition.step} is not asked before this step.`);
    }
    if (condition._tag === "Answered") {
      const options = asked._tag === "Scale" ? [] : asked.options;
      return options.some((option) => option.id === condition.option)
        ? []
        : problem(`${condition.step} has no option ${condition.option}.`);
    }
    return asked._tag === "Scale" && condition.value >= 1 && condition.value <= asked.points
      ? []
      : problem(`${condition.step} is not a scale with a point ${condition.value}.`);
  });

const orderProblems = (flow: Flow, step: Step, graph: Graph): ReadonlyArray<FlowProblem> => {
  if (step._tag === "Paywall") {
    const paid = graph.byId.get(step.paid);
    const skip = graph.byId.get(step.skip.to);
    return [
      ...(paid === undefined || paid._tag === "Success"
        ? []
        : [
            {
              rule: "paywall-paid" as const,
              step: step.id,
              message: "A checkout lands on a Success step.",
            },
          ]),
      ...(skip === undefined || skip._tag === "GetTheApp" || skip._tag === "InvitePartner"
        ? []
        : [
            {
              rule: "paywall-skip" as const,
              step: step.id,
              message: "Not paying leads straight on to the app or to inviting the partner.",
            },
          ]),
    ];
  }
  if (step._tag === "InvitePartner") {
    const later = [...graph.after(step.id)].some((id) => {
      const next = graph.byId.get(id);
      return next !== undefined && isQuestion(next);
    });
    const earlier = flow.steps.some(
      (other) => isQuestion(other) && graph.after(other.id).has(step.id),
    );
    return later || !earlier
      ? [
          {
            rule: "invite-order",
            step: step.id,
            message: "The partner is invited once every question is answered.",
          },
        ]
      : [];
  }
  return [];
};

/** Where something would be stored, counted, compared or sold: never before the age question. */
const AFTER_AGE: ReadonlyArray<Step["_tag"]> = ["Result", "Paywall", "Success", "InvitePartner"];

/**
 * One age question, after every question and before anything a run keeps or pays for, so the
 * answer can decide what happens to the answers.
 */
const ageProblems = (flow: Flow, graph: Graph): ReadonlyArray<FlowProblem> => {
  const checks = flow.steps.filter((step) => step._tag === "AgeCheck");
  const [check] = checks;
  if (check === undefined || checks.length > 1) {
    return [{ rule: "age-check", step: null, message: "A flow asks the age exactly once." }];
  }
  const later = graph.after(check.id);
  const misplaced = flow.steps.filter((step) =>
    isQuestion(step) ? later.has(step.id) : AFTER_AGE.includes(step._tag) && !later.has(step.id),
  );
  return misplaced.map((step) => ({
    rule: "age-check" as const,
    step: step.id,
    message: isQuestion(step)
      ? "Questions come before the age question."
      : "Results, the paywall and the partner come after the age question.",
  }));
};

const copyProblems = (flow: Flow): ReadonlyArray<FlowProblem> => {
  const problems: Array<FlowProblem> = [];
  for (const step of flow.steps) {
    const placeholders = stringsOf(step).flatMap((text) => text.match(/\{[^}]*\}/g) ?? []);
    const unknown = placeholders.filter((placeholder) => placeholder !== partnerPlaceholder);
    if (unknown.length > 0) {
      problems.push({
        rule: "placeholder",
        step: step.id,
        message: `Only ${partnerPlaceholder} may be filled in; found ${unknown.join(", ")}.`,
      });
    }
  }
  if (!flow.disclaimer.includes(requiredDisclaimer)) {
    problems.push({
      rule: "disclaimer",
      step: null,
      message: `The disclaimer says "${requiredDisclaimer}"`,
    });
  }
  return problems;
};

/**
 * A flow with `readings` gives every question a `talk` line and every topic its questions use
 * exactly one reading. A flow without them is an older version and keeps its old rules.
 */
const readingProblems = (flow: Flow): ReadonlyArray<FlowProblem> => {
  if (flow.readings === undefined) return [];
  const questions = flow.steps.filter(isQuestion);
  const missingTalk = questions
    .filter((question) => question.talk === undefined)
    .map((question) => ({
      rule: "readings" as const,
      step: question.id,
      message: "A question needs a talk line once the flow has readings.",
    }));
  const used = new Set(questions.map((question) => question.topic));
  const given = flow.readings.map((reading) => reading.topic);
  const missing = [...used].filter((topic) => !given.includes(topic));
  const extra = given.filter((topic) => !used.has(topic));
  const twice = given.filter((topic, index) => given.indexOf(topic) !== index);
  const topicProblems = [
    ...missing.map((topic) => `No reading for ${topic}.`),
    ...extra.map((topic) => `No question is about ${topic}.`),
    ...twice.map((topic) => `Two readings for ${topic}.`),
  ].map((message) => ({ rule: "readings" as const, step: null, message }));
  return [...missingTalk, ...topicProblems];
};

/**
 * Everything wrong with a decoded flow, in the order a person would fix it; empty means it can be
 * published. With no cycle and every way on known, every path ends at the one step that has no
 * way on, GetTheApp.
 */
export const validateFlow = (flow: Flow): ReadonlyArray<FlowProblem> => {
  const graph = graphOf(flow);
  return [
    ...structureProblems(flow, graph),
    ...flow.steps.flatMap(questionProblems),
    ...flow.steps.flatMap((step) => conditionProblems(step, graph)),
    ...flow.steps.flatMap((step) => orderProblems(flow, step, graph)),
    ...ageProblems(flow, graph),
    ...copyProblems(flow),
    ...readingProblems(flow),
  ];
};
