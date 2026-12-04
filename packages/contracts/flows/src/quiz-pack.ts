import { Schema } from "effect";
import type { Answers } from "./answers.ts";
import { Copy, type Flow, FlowSlug, Option, Scoring, StepId, Topic, TopicReading } from "./flow.ts";
import { labelsOf } from "./read-back.ts";
import { compareQuestions } from "./scoring.ts";
import { answerOf, isQuestion } from "./steps.ts";

/**
 * A quiz pack the app asks in the Us tab (docs/plus-pair.md). Its questions are the web flow's,
 * with no way on, and `talk` is required: the reading offers it where the answers differ.
 */
const packQuestion = {
  id: StepId,
  topic: Topic,
  question: Copy,
  /** The idea to try where the two answers differ. */
  prompt: Copy,
  /** A question to ask each other where the two answers differ. */
  talk: Copy,
};

export const PackQuestion = Schema.Union([
  Schema.TaggedStruct("SingleChoice", { ...packQuestion, options: Schema.Array(Option) }),
  Schema.TaggedStruct("MultiChoice", {
    ...packQuestion,
    options: Schema.Array(Option),
    min: Schema.Int,
    max: Schema.Int,
  }),
  Schema.TaggedStruct("Scale", {
    ...packQuestion,
    low: Copy,
    high: Copy,
    points: Schema.Literals([3, 5]),
  }),
]);
export type PackQuestion = typeof PackQuestion.Type;

/** Bumped when a question or an option changes, so answers kept under the old one are dropped. */
export const PackVersion = Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: 10_000 }));

export const QuizPack = Schema.Struct({
  slug: FlowSlug,
  version: PackVersion,
  title: Copy,
  /** One line on the pack's card. */
  line: Copy,
  questions: Schema.Array(PackQuestion),
  readings: Schema.Array(TopicReading),
  scoring: Scoring,
});
export type QuizPack = typeof QuizPack.Type;

/** `free`: anyone may answer it. `plus`: answering needs Plus. The reading is Plus for every pack. */
export const PackAccess = Schema.Literals(["free", "plus"]);
export type PackAccess = typeof PackAccess.Type;

/** What the catalog lists of a pack, before anyone opens it. */
export const PackSummary = Schema.Struct({
  slug: FlowSlug,
  version: PackVersion,
  title: Copy,
  line: Copy,
  questions: Schema.Int,
  access: PackAccess,
});
export type PackSummary = typeof PackSummary.Type;

/** A question as the app shows it: no `talk` or `prompt`, which belong to the Plus reading. */
const shownQuestion = { id: StepId, topic: Topic, question: Copy };

export const ShownQuestion = Schema.Union([
  Schema.TaggedStruct("SingleChoice", { ...shownQuestion, options: Schema.Array(Option) }),
  Schema.TaggedStruct("MultiChoice", {
    ...shownQuestion,
    options: Schema.Array(Option),
    min: Schema.Int,
    max: Schema.Int,
  }),
  Schema.TaggedStruct("Scale", {
    ...shownQuestion,
    low: Copy,
    high: Copy,
    points: Schema.Literals([3, 5]),
  }),
]);
export type ShownQuestion = typeof ShownQuestion.Type;

/** A pack's questions as the app asks them. */
export const PairQuiz = Schema.Struct({
  slug: FlowSlug,
  version: PackVersion,
  title: Copy,
  questions: Schema.Array(ShownQuestion),
});
export type PairQuiz = typeof PairQuiz.Type;

/**
 * Both answers to every question, free for both partners, from the caller's side. An empty list is
 * a question that person skipped; `matched` is null unless both answered.
 */
export const SideBySide = Schema.Struct({
  matched: Schema.Int,
  total: Schema.Int,
  questions: Schema.Array(
    Schema.Struct({
      step: StepId,
      topic: Topic,
      question: Copy,
      mine: Schema.Array(Copy),
      partner: Schema.Array(Copy),
      matched: Schema.NullOr(Schema.Boolean),
    }),
  ),
});
export type SideBySide = typeof SideBySide.Type;

/** The Plus part: a line per theme, and where the answers differ, a talk line and an idea. */
export const Reading = Schema.Struct({
  themes: Schema.Array(
    Schema.Struct({ topic: Topic, matched: Schema.Int, total: Schema.Int, line: Copy }),
  ),
  differences: Schema.Array(
    Schema.Struct({
      step: StepId,
      topic: Topic,
      question: Copy,
      mine: Schema.Array(Copy),
      partner: Schema.Array(Copy),
      talk: Copy,
      idea: Copy,
    }),
  ),
});
export type Reading = typeof Reading.Type;

export interface PackCopy {
  readonly version: number;
  readonly title: string;
  readonly line: string;
}

/**
 * The pack the app asks from a web flow that has readings and a talk line on every question;
 * undefined for one that doesn't (`validateFlow` reports which).
 */
export const packOfFlow = (flow: Flow, copy: PackCopy): QuizPack | undefined => {
  const steps = flow.steps.filter(isQuestion);
  const questions = steps.flatMap((step): Array<PackQuestion> => {
    if (step.talk === undefined) return [];
    const { next: _next, talk, ...rest } = step;
    return [{ ...rest, talk }];
  });
  if (flow.readings === undefined || questions.length !== steps.length) return undefined;
  return {
    slug: flow.slug,
    version: copy.version,
    title: copy.title,
    line: copy.line,
    questions,
    readings: flow.readings,
    scoring: flow.scoring,
  };
};

/** The first pack in the catalog is free to answer; every later one needs Plus. */
export const packAccess = (position: number): PackAccess => (position === 0 ? "free" : "plus");

export const packSummaries = (packs: ReadonlyArray<QuizPack>): ReadonlyArray<PackSummary> =>
  packs.map((pack, position) => ({
    slug: pack.slug,
    version: pack.version,
    title: pack.title,
    line: pack.line,
    questions: pack.questions.length,
    access: packAccess(position),
  }));

export const pairQuizOf = (pack: QuizPack): PairQuiz => ({
  slug: pack.slug,
  version: pack.version,
  title: pack.title,
  questions: pack.questions.map(({ talk: _talk, prompt: _prompt, ...shown }) => shown),
});

const labelsFor = (question: PackQuestion, answers: Answers): ReadonlyArray<string> => {
  const answer = answerOf(answers, question.id);
  return answer === undefined ? [] : labelsOf(question, answer);
};

export const sideBySide = (pack: QuizPack, mine: Answers, partner: Answers): SideBySide => {
  const comparison = compareQuestions(pack.questions, pack.scoring, mine, partner);
  const matchedById = new Map(comparison.questions.map((c) => [c.step.id, c.matched]));
  return {
    matched: comparison.matched,
    total: comparison.total,
    questions: pack.questions.map((question) => ({
      step: question.id,
      topic: question.topic,
      question: question.question,
      mine: labelsFor(question, mine),
      partner: labelsFor(question, partner),
      matched: matchedById.get(question.id) ?? null,
    })),
  };
};

/** Every question of a theme matched, some did, or none did. A theme with none compared is left out. */
const lineFor = (reading: TopicReading, matched: number, total: number): string => {
  if (matched === total) return reading.all;
  if (matched === 0) return reading.none;
  return reading.some;
};

export const reading = (pack: QuizPack, mine: Answers, partner: Answers): Reading => {
  const comparison = compareQuestions(pack.questions, pack.scoring, mine, partner);
  const themes = comparison.topics.flatMap((count) => {
    const lines = pack.readings.find((candidate) => candidate.topic === count.topic);
    if (lines === undefined || count.total === 0) return [];
    return [{ ...count, line: lineFor(lines, count.matched, count.total) }];
  });
  const differences = comparison.questions
    .filter((compared) => !compared.matched)
    .map(({ step, first, second }) => ({
      step: step.id,
      topic: step.topic,
      question: step.question,
      mine: labelsOf(step, first),
      partner: labelsOf(step, second),
      talk: step.talk,
      idea: step.prompt,
    }));
  return { themes, differences };
};
