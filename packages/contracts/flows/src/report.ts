import { Schema } from "effect";
import type { Answers } from "./answers.ts";
import { Copy, type Flow, FlowSlug, StepId, Topic } from "./flow.ts";
import { labelsOf } from "./read-back.ts";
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
