import { Schema } from "effect";
import { ClientEventName, ServerEventName } from "@billet/contracts-domain/metrics";
import { Duration } from "./duration.ts";

// A journey is one file: the funnel's steps, how they are joined and cut, and the surveys asked on
// a step or on the way out between two steps (docs/journeys.md). The admin counts it, the server
// decides when a survey is due, and the clients render what it names.

const slugPattern = /^[a-z0-9][a-z0-9-]{0,39}$/;

export const JourneyId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("JourneyId"),
);
export type JourneyId = typeof JourneyId.Type;

export const JourneyStepId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("JourneyStepId"),
);
export type JourneyStepId = typeof JourneyStepId.Type;

export const SurveyId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("SurveyId"),
);
export type SurveyId = typeof SurveyId.Type;

export const QuestionId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("QuestionId"),
);
export type QuestionId = typeof QuestionId.Type;

export const AnswerOptionId = Schema.String.check(Schema.isPattern(slugPattern)).pipe(
  Schema.brand("AnswerOptionId"),
);
export type AnswerOptionId = typeof AnswerOptionId.Type;

/** A key into `i18n/<language>.json`: `first-game.nps.score`. */
export const TextKey = Schema.String.check(
  Schema.isPattern(/^[a-z0-9-]+(\.[a-z0-9-]+){1,4}$/),
).pipe(Schema.brand("JourneyTextKey"));
export type TextKey = typeof TextKey.Type;

const Title = Schema.String.check(Schema.isMinLength(1), Schema.isMaxLength(120));

/** Every name a person can have; `AccountDeleted` has no person once it happens. */
export const journeyEventNames: ReadonlyArray<string> = [
  ...new Set([
    ...ServerEventName.literals.filter((name) => name !== "AccountDeleted"),
    ...ClientEventName.literals,
  ]),
];

export const JourneyEventName = Schema.String.check(
  Schema.makeFilter((name) => journeyEventNames.includes(name) || `${name} is not an event`),
);
export type JourneyEventName = typeof JourneyEventName.Type;

/**
 * What joins one step to the next. `account` is a person's `analytics_id`, `pair` the pair hash.
 * `visit` (one page load's random id), `invite` (the invite code's hash) and `campaign` (the App
 * Store `ct` or `utm_campaign`) are the web's, read from the web columns.
 */
export const JourneyKey = Schema.Literals(["account", "pair", "visit", "invite", "campaign"]);
export type JourneyKey = typeof JourneyKey.Type;

/** `strict`: each step at or after the one before. `any`: every step inside the window. */
export const JourneyOrder = Schema.Literals(["strict", "any"]);
export type JourneyOrder = typeof JourneyOrder.Type;

/** A column of an event row a step may filter on, or a breakdown may cut by. */
export const EventField = Schema.Literals([
  "detail",
  "app_version",
  "os",
  "platform",
  "source",
  "utm_source",
  "utm_medium",
  "utm_campaign",
  "referrer",
]);
export type EventField = typeof EventField.Type;

/** Catalogue ids, versions and domains only: letters, digits, dots, hyphens and underscores. */
export const FilterValue = Schema.String.check(
  Schema.isPattern(/^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$/),
);
export type FilterValue = typeof FilterValue.Type;

const FilterValues = Schema.Array(FilterValue).check(Schema.isMinLength(1));

export const StepFilter = Schema.Union([
  Schema.Struct({ field: EventField, is: FilterValue }),
  Schema.Struct({ field: EventField, in: FilterValues }),
  Schema.Struct({ field: EventField, notIn: FilterValues }),
  Schema.Struct({ field: EventField, prefix: FilterValue }),
]);
export type StepFilter = typeof StepFilter.Type;

export const JourneyStep = Schema.Struct({
  id: JourneyStepId,
  label: Title,
  /** Any one of them is the step. */
  events: Schema.Array(JourneyEventName).check(Schema.isMinLength(1)),
  where: Schema.optionalKey(Schema.Array(StepFilter)),
  /** `pair`: an event by either partner counts, once the person is in a pair. `account` only. */
  by: Schema.optionalKey(Schema.Literals(["self", "pair"])),
  /** `separate`: no honest link to the steps before, so it is counted apart and labelled so. */
  link: Schema.optionalKey(Schema.Literals(["unit", "separate"])),
});
export type JourneyStep = typeof JourneyStep.Type;

export const ExperimentBreakdown = Schema.Struct({
  experiment: Schema.String.check(Schema.isPattern(/^[a-z0-9][a-z0-9-]{0,39}$/)),
});

export const Breakdown = Schema.Union([EventField, ExperimentBreakdown]);
export type Breakdown = typeof Breakdown.Type;

export const breakdownName = (breakdown: Breakdown): string =>
  typeof breakdown === "string" ? breakdown : `experiment:${breakdown.experiment}`;

export const Platform = Schema.Literals(["ios", "web"]);
export type Platform = typeof Platform.Type;

export const Language = Schema.Literals(["en", "ru"]);
export type Language = typeof Language.Type;

export const QuestionKind = Schema.Union([
  Schema.TaggedStruct("Single", { options: Schema.Array(AnswerOptionId) }),
  Schema.TaggedStruct("Multi", {
    options: Schema.Array(AnswerOptionId),
    min: Schema.Int,
    max: Schema.Int,
  }),
  Schema.TaggedStruct("Scale", { min: Schema.Int, max: Schema.Int }),
  /** 0 to 10, "how likely are you to recommend". */
  Schema.TaggedStruct("Nps", {}),
  Schema.TaggedStruct("Text", {
    maxLength: Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: 500 })),
  }),
]);
export type QuestionKind = typeof QuestionKind.Type;

export const AnswerCondition = Schema.Union([
  Schema.Struct({ option: AnswerOptionId }),
  Schema.Struct({ atLeast: Schema.Int }),
  Schema.Struct({ atMost: Schema.Int }),
]);
export type AnswerCondition = typeof AnswerCondition.Type;

export const QuestionNext = Schema.Struct({
  when: AnswerCondition,
  goto: Schema.Union([QuestionId, Schema.Literal("end")]),
});
export type QuestionNext = typeof QuestionNext.Type;

/** Without a rule that holds, the next question in the list; after the last, the end. */
export const Question = Schema.Struct({
  id: QuestionId,
  text: TextKey,
  kind: QuestionKind,
  next: Schema.optionalKey(Schema.Array(QuestionNext)),
});
export type Question = typeof Question.Type;

export const SurveyAt = Schema.Union([
  Schema.Struct({ step: JourneyStepId, delay: Schema.optionalKey(Duration) }),
  /** `after` happened and `before` did not follow within `within`. */
  Schema.Struct({
    dropOff: Schema.Struct({ after: JourneyStepId, before: JourneyStepId, within: Duration }),
  }),
]);
export type SurveyAt = typeof SurveyAt.Type;

export const SurveyShow = Schema.Struct({
  platforms: Schema.Array(Platform).check(Schema.isMinLength(1)),
  /** Every language when absent. */
  languages: Schema.optionalKey(Schema.Array(Language).check(Schema.isMinLength(1))),
  /** Percent of units, by a stable hash of the unit and the survey. */
  sample: Schema.Int.check(Schema.isBetween({ minimum: 0, maximum: 100 })),
  frequency: Schema.Union([Schema.Literal("once"), Schema.Struct({ every: Duration })]),
  /** No other survey to the same person within it. */
  cooldown: Duration,
  skipAnswered: Schema.Boolean,
});
export type SurveyShow = typeof SurveyShow.Type;

export const Survey = Schema.Struct({
  id: SurveyId,
  at: SurveyAt,
  show: SurveyShow,
  first: QuestionId,
  questions: Schema.Array(Question).check(Schema.isMinLength(1)),
});
export type Survey = typeof Survey.Type;

export const Journey = Schema.Struct({
  id: JourneyId,
  /** Raised when what it counts or asks changes; answers keep the version they were given in. */
  version: Schema.Int.check(Schema.isGreaterThanOrEqualTo(1)),
  title: Title,
  description: Schema.optionalKey(Schema.String.check(Schema.isMaxLength(400))),
  key: JourneyKey,
  order: JourneyOrder,
  /** From step 1 to the last step. */
  window: Duration,
  steps: Schema.Array(JourneyStep),
  breakdowns: Schema.Array(Breakdown),
  surveys: Schema.optionalKey(Schema.Array(Survey)),
}).annotate({ identifier: "Journey" });
export type Journey = typeof Journey.Type;

export const minSteps = 2;
export const maxSteps = 8;
