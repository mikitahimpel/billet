import type { Answer, Answers } from "./answers.ts";
import type { QuestionStep, Step, StepId } from "./flow.ts";

/**
 * What a renderer needs to walk a flow, with no Schema in it, so a page that only shows a flow
 * ships no Effect (docs/web-flows.md#the-public-runtime-astro-or-effect-ui).
 */

/** `{partner}` is the only placeholder copy may hold (`validateFlow` checks it). */
export const partnerPlaceholder = "{partner}";

export const isQuestion = (step: Step): step is QuestionStep =>
  step._tag === "SingleChoice" || step._tag === "MultiChoice" || step._tag === "Scale";

/** The steps that may follow `step`, in the order they are written. */
export const nextSteps = (step: Step): ReadonlyArray<StepId> => {
  switch (step._tag) {
    case "Paywall":
      return [step.paid, step.skip.to];
    case "GetTheApp":
      return [];
    case "Intro":
    case "Info":
    case "AgeCheck":
    case "SingleChoice":
    case "MultiChoice":
    case "Scale":
    case "InvitePartner":
    case "Result":
    case "Success":
      return step.next._tag === "Go"
        ? [step.next.to]
        : [...step.next.rules.map((rule) => rule.to), step.next.otherwise];
  }
};

export const answerOf = (answers: Answers, step: StepId): Answer | undefined =>
  new Map<StepId, Answer>(Object.entries(answers) as Array<[StepId, Answer]>).get(step);
