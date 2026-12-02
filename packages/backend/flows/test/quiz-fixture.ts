import { Schema } from "effect";
import type { Answer, Answers } from "@billet/contracts-flows/answers";
import { Flow, type FlowSlug, type QuestionStep } from "@billet/contracts-flows/flow";
import { isQuestion } from "@billet/contracts-flows/steps";
import raw from "@billet/contracts-flows/couples-quiz.json" with { type: "json" };

export const couplesQuiz: Flow = Schema.decodeUnknownSync(Flow)(raw);

const slugOf = Schema.decodeSync(Flow.fields.slug);

/** The couples quiz under another slug, so tests on one database never share a flow. */
export const quizAs = (slug: string): Flow => ({ ...couplesQuiz, slug: slugOf(slug) });

export const freshSlug = (): FlowSlug =>
  slugOf(`t-${crypto.randomUUID().replaceAll("-", "").slice(0, 16)}`);

const nthOption = (step: Extract<QuestionStep, { options: unknown }>, index: number) => {
  const option = step.options[index % step.options.length];
  if (option === undefined) throw new Error(`${step.id} has no options`);
  return option;
};

/** An answer to every question: option `pick` of each choice, point `pick + 1` of each scale. */
export const answersFor = (flow: Flow, pick = 0): Answers => {
  const answerOf = (step: QuestionStep): Answer => {
    switch (step._tag) {
      case "SingleChoice":
        return { _tag: "Single", option: nthOption(step, pick).id };
      case "MultiChoice":
        return {
          _tag: "Multi",
          options: step.options.slice(pick, pick + step.min).map(({ id }) => id),
        };
      case "Scale":
        return { _tag: "Scale", value: (pick % step.points) + 1 };
    }
  };
  return Object.fromEntries(flow.steps.filter(isQuestion).map((step) => [step.id, answerOf(step)]));
};
