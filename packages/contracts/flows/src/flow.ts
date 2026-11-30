import { Schema } from "effect";
import { OfferId } from "./offers.ts";

/** Bumped only together with a migration of stored flows in code. */
export const FlowSchemaVersion = Schema.Literal(1);

/** Every page of a flow carries it; `validateFlow` refuses a disclaimer without it. */
export const requiredDisclaimer = "For fun, not science.";

/** `{partner}` is the only placeholder copy may hold (`validateFlow` checks it). */
export const partnerPlaceholder = "{partner}";

const COPY_MAX = 400;

export const Copy = Schema.String.check(Schema.isMinLength(1), Schema.isMaxLength(COPY_MAX));

const slugPattern = /^[a-z0-9-]{1,40}$/;

export const StepId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("FlowStepId"),
);
export type StepId = typeof StepId.Type;

export const OptionId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("FlowOptionId"),
);
export type OptionId = typeof OptionId.Type;

export const FlowSlug = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("FlowSlug"),
);
export type FlowSlug = typeof FlowSlug.Type;

/**
 * What a question may be about. Nothing about sex, health, religion, politics, orientation, money
 * or violence: the quiz is a couple activity, never a measure of a person (docs/web-flows.md).
 */
export const Topic = Schema.Literals(["evenings", "weekends", "home", "plans", "little-things"]);
export type Topic = typeof Topic.Type;

/** A look the site already has; the editor offers names, never colours. */
export const Theme = Schema.Literals(["warm", "dusk"]);
export type Theme = typeof Theme.Type;

export const Option = Schema.Struct({ id: OptionId, label: Copy });
export type Option = typeof Option.Type;

/** Reads the run's own answers only: never time, device or anything outside the run. */
export type Condition =
  | { readonly _tag: "Answered"; readonly step: StepId; readonly option: OptionId }
  | { readonly _tag: "ScaleAtLeast"; readonly step: StepId; readonly value: number }
  | { readonly _tag: "All"; readonly conditions: ReadonlyArray<Condition> }
  | { readonly _tag: "Any"; readonly conditions: ReadonlyArray<Condition> };

type ConditionEncoded =
  | { readonly _tag: "Answered"; readonly step: string; readonly option: string }
  | { readonly _tag: "ScaleAtLeast"; readonly step: string; readonly value: number }
  | { readonly _tag: "All"; readonly conditions: ReadonlyArray<ConditionEncoded> }
  | { readonly _tag: "Any"; readonly conditions: ReadonlyArray<ConditionEncoded> };

export const Condition: Schema.Codec<Condition, ConditionEncoded> = Schema.Union([
  Schema.TaggedStruct("Answered", { step: StepId, option: OptionId }),
  Schema.TaggedStruct("ScaleAtLeast", { step: StepId, value: Schema.Int }),
  Schema.TaggedStruct("All", {
    conditions: Schema.Array(
      Schema.suspend((): Schema.Codec<Condition, ConditionEncoded> => Condition),
    ),
  }),
  Schema.TaggedStruct("Any", {
    conditions: Schema.Array(
      Schema.suspend((): Schema.Codec<Condition, ConditionEncoded> => Condition),
    ),
  }),
]);

export const Next = Schema.Union([
  Schema.TaggedStruct("Go", { to: StepId }),
  /** The first rule that holds wins; `otherwise` is required, so every run has a way on. */
  Schema.TaggedStruct("Branch", {
    rules: Schema.Array(Schema.Struct({ when: Condition, to: StepId })),
    otherwise: StepId,
  }),
]);
export type Next = typeof Next.Type;

/**
 * The free result shows one person's answers read back and words; there is no section that could
 * hold a score, because one person's answers have nothing to be compared with.
 */
export const ResultSection = Schema.Union([
  Schema.TaggedStruct("Text", { title: Copy, body: Copy }),
  Schema.TaggedStruct("Answers", { title: Copy, topics: Schema.Array(Topic) }),
]);
export type ResultSection = typeof ResultSection.Type;

/** A question for a couple: `prompt` is the conversation starter the report offers where the
 * two answers differ. */
const question = {
  id: StepId,
  topic: Topic,
  question: Copy,
  prompt: Copy,
  next: Next,
};

export const SingleChoice = Schema.TaggedStruct("SingleChoice", {
  ...question,
  options: Schema.Array(Option),
});
export const MultiChoice = Schema.TaggedStruct("MultiChoice", {
  ...question,
  options: Schema.Array(Option),
  min: Schema.Int,
  max: Schema.Int,
});
export const Scale = Schema.TaggedStruct("Scale", {
  ...question,
  low: Copy,
  high: Copy,
  points: Schema.Literals([3, 5]),
});

export const Step = Schema.Union([
  Schema.TaggedStruct("Intro", { id: StepId, title: Copy, body: Copy, next: Next }),
  Schema.TaggedStruct("Info", { id: StepId, title: Copy, body: Copy, next: Next }),
  SingleChoice,
  MultiChoice,
  Scale,
  /** The age question, with ranges fixed in code (`age.ts`). It comes after the questions and
   * before anything is stored, counted, sent to a pixel or sold (`validateFlow`). */
  Schema.TaggedStruct("AgeCheck", { id: StepId, title: Copy, next: Next }),
  Schema.TaggedStruct("InvitePartner", { id: StepId, title: Copy, body: Copy, next: Next }),
  Schema.TaggedStruct("Result", {
    id: StepId,
    title: Copy,
    sections: Schema.Array(ResultSection),
    next: Next,
  }),
  /** `paid` is where a finished checkout lands, `skip` the visible way on without paying. */
  Schema.TaggedStruct("Paywall", {
    id: StepId,
    offer: OfferId,
    title: Copy,
    benefits: Schema.Array(Copy),
    paid: StepId,
    skip: Schema.Struct({ label: Copy, to: StepId }),
  }),
  Schema.TaggedStruct("Success", { id: StepId, title: Copy, body: Copy, next: Next }),
  /** The end of every path. */
  Schema.TaggedStruct("GetTheApp", { id: StepId, title: Copy, body: Copy }),
]);
export type Step = typeof Step.Type;

export type QuestionStep = Extract<
  Step,
  { readonly _tag: "SingleChoice" | "MultiChoice" | "Scale" }
>;

export const isQuestion = (step: Step): step is QuestionStep =>
  step._tag === "SingleChoice" || step._tag === "MultiChoice" || step._tag === "Scale";

/**
 * How two answers to the same question count as a match. Single choices match on the same
 * option; multi choices when they share at least `multiChoiceShared` options; scales when they are
 * at most `scaleWithin` points apart.
 */
export const Scoring = Schema.Struct({
  multiChoiceShared: Schema.Int.check(Schema.isGreaterThanOrEqualTo(1)),
  scaleWithin: Schema.Literals([0, 1]),
});
export type Scoring = typeof Scoring.Type;

export const Flow = Schema.Struct({
  schema: FlowSchemaVersion,
  slug: FlowSlug,
  locale: Schema.Literals(["en"]),
  theme: Theme,
  steps: Schema.Array(Step),
  first: StepId,
  scoring: Scoring,
  /** What each age range may do, as `ageAccess` in `age.ts` says: payment only from 18, the
   * partner comparison from 16, a read-back of one's own answers from 13. */
  ageRule: Schema.Literal("from-16"),
  disclaimer: Copy,
});
export type Flow = typeof Flow.Type;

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
