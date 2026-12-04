import { type Answer, type Answers } from "./answers.ts";
import {
  type Condition,
  type Flow,
  type OptionId,
  type PlainQuestion,
  type QuestionStep,
  type Scoring,
  type Step,
  type StepId,
  type Topic,
} from "./flow.ts";
import { answerOf, isQuestion } from "./steps.ts";

/** Whether an answer fits its question: a known option, the allowed count, a point on the scale. */
export const answerFits = (step: PlainQuestion, answer: Answer): boolean => {
  const known = (option: OptionId) =>
    step._tag !== "Scale" && step.options.some((candidate) => candidate.id === option);
  switch (step._tag) {
    case "SingleChoice":
      return answer._tag === "Single" && known(answer.option);
    case "MultiChoice":
      return (
        answer._tag === "Multi" &&
        new Set(answer.options).size === answer.options.length &&
        answer.options.length >= step.min &&
        answer.options.length <= step.max &&
        answer.options.every(known)
      );
    case "Scale":
      return answer._tag === "Scale" && answer.value >= 1 && answer.value <= step.points;
  }
};

/**
 * Answers of different kinds never match. Two multi choices match when they share
 * `multiChoiceShared` options, or every option of the shorter pick, so two people who each
 * picked the same single option match.
 */
export const answersMatch = (a: Answer, b: Answer, scoring: Scoring) => {
  if (a._tag === "Single" && b._tag === "Single") return a.option === b.option;
  if (a._tag === "Multi" && b._tag === "Multi") {
    const shared = a.options.filter((option) => b.options.includes(option)).length;
    const needed = Math.min(scoring.multiChoiceShared, a.options.length, b.options.length);
    return shared >= Math.max(needed, 1);
  }
  if (a._tag === "Scale" && b._tag === "Scale")
    return Math.abs(a.value - b.value) <= scoring.scaleWithin;
  return false;
};

export const conditionHolds = (condition: Condition, answers: Answers): boolean => {
  switch (condition._tag) {
    case "Answered": {
      const answer = answerOf(answers, condition.step);
      if (answer?._tag === "Single") return answer.option === condition.option;
      if (answer?._tag === "Multi") return answer.options.includes(condition.option);
      return false;
    }
    case "ScaleAtLeast": {
      const answer = answerOf(answers, condition.step);
      return answer?._tag === "Scale" && answer.value >= condition.value;
    }
    case "All":
      return condition.conditions.every((inner) => conditionHolds(inner, answers));
    case "Any":
      return condition.conditions.some((inner) => conditionHolds(inner, answers));
  }
};

/** Where a run goes after `step`, given its answers so far. A Paywall's way on is the
 * checkout's outcome, not an answer, so it has none here. */
export const nextStep = (step: Step, answers: Answers): StepId | undefined => {
  if (step._tag === "Paywall" || step._tag === "GetTheApp") return undefined;
  if (step.next._tag === "Go") return step.next.to;
  const rule = step.next.rules.find(({ when }) => conditionHolds(when, answers));
  return rule?.to ?? step.next.otherwise;
};

export interface QuestionComparison<Q extends PlainQuestion = QuestionStep> {
  readonly step: Q;
  readonly first: Answer;
  readonly second: Answer;
  readonly matched: boolean;
}

export interface TopicCount {
  readonly topic: Topic;
  readonly matched: number;
  readonly total: number;
}

/** A count anyone can check ("7 of 10"), never a percentage that reads as a measurement. */
export interface Comparison<Q extends PlainQuestion = QuestionStep> {
  readonly matched: number;
  readonly total: number;
  readonly topics: ReadonlyArray<TopicCount>;
  readonly questions: ReadonlyArray<QuestionComparison<Q>>;
}

/** Only questions both answered, with answers that fit, are compared. */
export const compareQuestions = <Q extends PlainQuestion>(
  questions: ReadonlyArray<Q>,
  scoring: Scoring,
  first: Answers,
  second: Answers,
): Comparison<Q> => {
  const compared = questions.flatMap((step): Array<QuestionComparison<Q>> => {
    const a = answerOf(first, step.id);
    const b = answerOf(second, step.id);
    if (a === undefined || b === undefined || !answerFits(step, a) || !answerFits(step, b))
      return [];
    return [{ step, first: a, second: b, matched: answersMatch(a, b, scoring) }];
  });
  const topicsInOrder = [...new Set(compared.map(({ step }) => step.topic))];
  const topics = topicsInOrder.map((topic) => {
    const ofTopic = compared.filter(({ step }) => step.topic === topic);
    return {
      topic,
      matched: ofTopic.filter(({ matched }) => matched).length,
      total: ofTopic.length,
    };
  });
  return {
    matched: compared.filter(({ matched }) => matched).length,
    total: compared.length,
    topics,
    questions: compared,
  };
};

export const compareAnswers = (flow: Flow, first: Answers, second: Answers): Comparison =>
  compareQuestions(flow.steps.filter(isQuestion), flow.scoring, first, second);
