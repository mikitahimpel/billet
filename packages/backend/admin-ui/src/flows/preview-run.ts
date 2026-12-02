import type { Answer, Answers } from "@billet/contracts-flows/answers";
import type { Flow, Step, StepId } from "@billet/contracts-flows/flow";
import { nextStep } from "@billet/contracts-flows/scoring";

/** Where a preview stands: the step shown, what was answered on the way, and the way back. */
export interface PreviewRun {
  readonly at: StepId;
  readonly answers: Answers;
  readonly trail: ReadonlyArray<StepId>;
}

/** A draw in [0, 1), so a test can pass a fixed sequence. */
export type Draw = () => number;

/** More steps than any flow the editor would keep; a walk past it means a loop. */
const MAX_WALK = 200;

export const startRun = (flow: Flow): PreviewRun => ({ at: flow.first, answers: {}, trail: [] });

export const stepOf = (flow: Flow, id: StepId): Step | undefined =>
  flow.steps.find((step) => step.id === id);

const pick = <A>(items: ReadonlyArray<A>, draw: Draw): A | undefined =>
  items[Math.floor(draw() * items.length)];

/** Any answer that fits the step, or none for a step that asks nothing. */
export const randomAnswer = (step: Step, draw: Draw): Answer | undefined => {
  switch (step._tag) {
    case "SingleChoice": {
      const option = pick(step.options, draw);
      return option === undefined ? undefined : { _tag: "Single", option: option.id };
    }
    case "MultiChoice": {
      const span = step.max - step.min + 1;
      const count = step.min + Math.floor(draw() * span);
      const left = [...step.options];
      const chosen = Array.from({ length: count }, () =>
        left.splice(Math.floor(draw() * left.length), 1),
      );
      return { _tag: "Multi", options: chosen.flat().map(({ id }) => id) };
    }
    case "Scale":
      return { _tag: "Scale", value: 1 + Math.floor(draw() * step.points) };
    case "Intro":
    case "Info":
    case "AgeCheck":
    case "InvitePartner":
    case "Result":
    case "Paywall":
    case "Success":
    case "GetTheApp":
      return undefined;
  }
};

/** The step after `run.at` with `answer` given, or the same run at the end of a path. A paywall
 * goes on by `paid` when `paid` is true, else by its skip. */
export const advance = (
  flow: Flow,
  run: PreviewRun,
  answer: Answer | undefined,
  paid = false,
): PreviewRun => {
  const step = stepOf(flow, run.at);
  if (step === undefined) return run;
  const answers = answer === undefined ? run.answers : { ...run.answers, [step.id]: answer };
  const to = step._tag === "Paywall" ? (paid ? step.paid : step.skip.to) : nextStep(step, answers);
  if (to === undefined) return run;
  return { at: to, answers, trail: [...run.trail, run.at] };
};

export const back = (run: PreviewRun): PreviewRun => {
  const previous = run.trail.at(-1);
  if (previous === undefined) return run;
  const answers = Object.fromEntries(
    Object.entries(run.answers).filter(([step]) => step !== previous),
  ) as Answers;
  return { at: previous, answers, trail: run.trail.slice(0, -1) };
};

/** A whole path at random from the first step to its end, for "Run through". */
export const runThrough = (flow: Flow, draw: Draw): ReadonlyArray<StepId> => {
  let run = startRun(flow);
  for (let walked = 0; walked < MAX_WALK; walked += 1) {
    const step = stepOf(flow, run.at);
    if (step === undefined) break;
    const next = advance(flow, run, randomAnswer(step, draw), draw() < 0.5);
    if (next.at === run.at) break;
    run = next;
  }
  return [...run.trail, run.at];
};
