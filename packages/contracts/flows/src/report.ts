import { Schema } from "effect";
import { answerOf, type Answer, type Answers } from "./answers.ts";
import { Copy, type Flow, FlowSlug, isQuestion, type QuestionStep, StepId, Topic } from "./flow.ts";
import { compareAnswers } from "./scoring.ts";

/** What the free pages show of a comparison: a count, never a percentage. */
export const ShortComparison = Schema.Struct({
  matched: Schema.Int,
  total: Schema.Int,
});
export type ShortComparison = typeof ShortComparison.Type;

/** One person's answers read back as the labels they chose, for the free result. */
export const ReadBackAnswer = Schema.Struct({
  step: StepId,
  topic: Topic,
  question: Copy,
  answer: Schema.Array(Copy),
});
export type ReadBackAnswer = typeof ReadBackAnswer.Type;

/**
 * The full pair report, a Plus benefit, on the web and in the app. `first` is the person who
 * started the run, `second` the partner who answered through the link.
 */
export const PairReport = Schema.Struct({
  flow: FlowSlug,
  matched: Schema.Int,
  total: Schema.Int,
  topics: Schema.Array(Schema.Struct({ topic: Topic, matched: Schema.Int, total: Schema.Int })),
  questions: Schema.Array(
    Schema.Struct({
      step: StepId,
      topic: Topic,
      question: Copy,
      first: Schema.Array(Copy),
      second: Schema.Array(Copy),
      matched: Schema.Boolean,
      /** Only where the answers differ: something to talk about. */
      prompt: Schema.NullOr(Copy),
    }),
  ),
});
export type PairReport = typeof PairReport.Type;

/** The labels an answer stands for; a scale reads as its point and its two ends. */
export const labelsOf = (step: QuestionStep, answer: Answer): ReadonlyArray<string> => {
  switch (answer._tag) {
    case "Single":
    case "Multi": {
      const chosen = answer._tag === "Single" ? [answer.option] : answer.options;
      const options = step._tag === "Scale" ? [] : step.options;
      return options.filter((option) => chosen.includes(option.id)).map((option) => option.label);
    }
    case "Scale":
      return step._tag === "Scale"
        ? [`${answer.value} of ${step.points} (${step.low} to ${step.high})`]
        : [];
  }
};

export const readBack = (flow: Flow, answers: Answers): ReadonlyArray<ReadBackAnswer> =>
  flow.steps.filter(isQuestion).flatMap((step) => {
    const answer = answerOf(answers, step.id);
    if (answer === undefined) return [];
    const labels = labelsOf(step, answer);
    return labels.length === 0
      ? []
      : [{ step: step.id, topic: step.topic, question: step.question, answer: labels }];
  });

export const shortComparison = (flow: Flow, first: Answers, second: Answers): ShortComparison => {
  const { matched, total } = compareAnswers(flow, first, second);
  return { matched, total };
};

export const pairReport = (flow: Flow, first: Answers, second: Answers): PairReport => {
  const comparison = compareAnswers(flow, first, second);
  return {
    flow: flow.slug,
    matched: comparison.matched,
    total: comparison.total,
    topics: comparison.topics,
    questions: comparison.questions.map((compared) => ({
      step: compared.step.id,
      topic: compared.step.topic,
      question: compared.step.question,
      first: labelsOf(compared.step, compared.first),
      second: labelsOf(compared.step, compared.second),
      matched: compared.matched,
      prompt: compared.matched ? null : compared.step.prompt,
    })),
  };
};
