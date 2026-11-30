import { Schema } from "effect";
import { OptionId, StepId } from "./flow.ts";

/** One person's answer to one question, by the question's kind. */
export const Answer = Schema.Union([
  Schema.TaggedStruct("Single", { option: OptionId }),
  Schema.TaggedStruct("Multi", { options: Schema.Array(OptionId) }),
  Schema.TaggedStruct("Scale", { value: Schema.Int }),
]);
export type Answer = typeof Answer.Type;

/** A run's answers by question. A question someone skipped past on a branch is absent. */
export const Answers = Schema.Record(StepId, Answer);
export type Answers = typeof Answers.Type;

export const answerOf = (answers: Answers, step: StepId): Answer | undefined =>
  new Map<StepId, Answer>(Object.entries(answers) as Array<[StepId, Answer]>).get(step);
