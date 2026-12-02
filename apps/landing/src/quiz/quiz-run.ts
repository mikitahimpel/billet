import { type AgeBand } from "@billet/contracts-flows/age";
import type { Answer, Answers } from "@billet/contracts-flows/answers";
import { type Flow, type Step, type StepId } from "@billet/contracts-flows/flow";
import { answerFits, nextStep } from "@billet/contracts-flows/scoring";
import { type AgeAccess, ageAccess, landingStep } from "@billet/contracts-flows/age-rules";
import { isQuestion } from "@billet/contracts-flows/steps";

/**
 * Where a run stands and the way on from each screen, with no page and no server. The first
 * person walks the flow's steps; their partner answers its questions and the age step, then sees
 * the comparison (16 and over) or their own answers (13 to 15).
 */

export type QuizRole = "first" | "partner";

export type Screen =
  | { readonly kind: "step"; readonly id: StepId }
  | { readonly kind: "compared" }
  | { readonly kind: "own-answers" }
  | { readonly kind: "ended" };

export interface RunState {
  readonly screen: Screen;
  readonly history: ReadonlyArray<Screen>;
  readonly answers: Answers;
  readonly age: AgeBand | null;
}

export const startState = (flow: Flow): RunState => ({
  screen: { kind: "step", id: flow.first },
  history: [],
  answers: {},
  age: null,
});

export const stepOf = (flow: Flow, id: StepId): Step | undefined =>
  flow.steps.find((step) => step.id === id);

export const answerOf = (answers: Answers, id: StepId): Answer | undefined =>
  new Map(Object.entries(answers) as Array<[StepId, Answer]>).get(id);

/** Before the age answer a run only meets the intro and the questions, which every range sees. */
export const accessOf = (state: RunState): AgeAccess | null =>
  state.age === null ? null : ageAccess(state.age);

/** The screen a run heading for `id` shows, passing over the steps its age range may not see. */
export const landOn = (
  flow: Flow,
  role: QuizRole,
  state: RunState,
  id: StepId | undefined,
): Screen => {
  const access = accessOf(state);
  if (access === null) return id === undefined ? { kind: "ended" } : { kind: "step", id };
  if (!access.continues) return { kind: "ended" };
  if (role === "partner") {
    const step = id === undefined ? undefined : stepOf(flow, id);
    const stillAsking = step !== undefined && isQuestion(step);
    if (stillAsking) return { kind: "step", id: step.id };
    return access.compares ? { kind: "compared" } : { kind: "own-answers" };
  }
  const landed = id === undefined ? undefined : landingStep(flow, id, state.answers, access);
  return landed === undefined ? { kind: "ended" } : { kind: "step", id: landed };
};

export const afterStep = (flow: Flow, role: QuizRole, state: RunState, step: Step): Screen =>
  landOn(flow, role, state, nextStep(step, state.answers));

export const go = (state: RunState, screen: Screen): RunState => ({
  ...state,
  screen,
  history: [...state.history, state.screen],
});

export const back = (state: RunState): RunState => {
  const previous = state.history.at(-1);
  if (previous === undefined) return state;
  return { ...state, screen: previous, history: state.history.slice(0, -1) };
};

export const answer = (state: RunState, id: StepId, given: Answer): RunState => ({
  ...state,
  answers: { ...state.answers, [id]: given },
});

/** Under 13 the run ends at once and forgets its answers. */
export const answerAge = (
  flow: Flow,
  role: QuizRole,
  state: RunState,
  step: Step,
  age: AgeBand,
): RunState => {
  const aged: RunState = { ...state, age };
  if (!ageAccess(age).continues) {
    return { ...startState(flow), age, screen: { kind: "ended" } };
  }
  return go(aged, afterStep(flow, role, aged, step));
};

export const fits = (step: Step, given: Answer | undefined): boolean =>
  given !== undefined && isQuestion(step) && answerFits(step, given);

/** The question's place among the flow's questions, from 1, for the progress bar. */
export const questionPlace = (flow: Flow, id: StepId) => {
  const questions = flow.steps.filter(isQuestion);
  return { place: questions.findIndex((step) => step.id === id) + 1, of: questions.length };
};

/** The option ids an `answered` event carries, or a scale's point as text. */
export const answeredOptions = (given: Answer): ReadonlyArray<string> => {
  switch (given._tag) {
    case "Single":
      return [given.option];
    case "Multi":
      return given.options;
    case "Scale":
      return [String(given.value)];
  }
};
