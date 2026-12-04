import type { Answer, Answers } from "./answers.ts";
import type { Flow, PlainQuestion } from "./flow.ts";
import type { ReadBackAnswer } from "./report.ts";
import { answerOf, isQuestion } from "./steps.ts";

/** The labels an answer stands for; a scale reads as its point and its two ends. */
export const labelsOf = (step: PlainQuestion, answer: Answer): ReadonlyArray<string> => {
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
