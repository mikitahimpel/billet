import { maxWindowMillis, millisOf } from "./duration.ts";
import {
  type EventField,
  type Journey,
  type JourneyKey,
  type Question,
  type Survey,
  maxSteps,
  minSteps,
} from "./journey.ts";

export interface JourneyProblem {
  readonly rule: string;
  readonly message: string;
}

/**
 * The keys and fields the events table has today. The web's are added with the web events'
 * columns; until then a journey that needs them is refused rather than counted as empty.
 */
export const availableKeys: ReadonlySet<JourneyKey> = new Set(["account", "pair"]);
export const availableFields: ReadonlySet<EventField> = new Set([
  "detail",
  "app_version",
  "os",
  "platform",
]);

/** Fields that only an app event carries; a web key has no build or system. */
const appOnlyFields: ReadonlySet<EventField> = new Set(["app_version", "os"]);

export interface Catalog {
  readonly [language: string]: Readonly<Record<string, string>>;
}

const problem = (rule: string, message: string): JourneyProblem => ({ rule, message });

const duplicates = (ids: ReadonlyArray<string>) =>
  ids.filter((id, index) => ids.indexOf(id) !== index);

const fieldProblems = (journey: Journey, field: EventField, where: string) => {
  const problems: Array<JourneyProblem> = [];
  if (!availableFields.has(field)) {
    problems.push(problem("field-unavailable", `${where}: ${field} is not in the events yet`));
  }
  const appKey = journey.key === "account" || journey.key === "pair";
  if (!appKey && appOnlyFields.has(field)) {
    problems.push(problem("field-key", `${where}: ${field} has no value for ${journey.key}`));
  }
  return problems;
};

const stepProblems = (journey: Journey): ReadonlyArray<JourneyProblem> => {
  const problems: Array<JourneyProblem> = [];
  const count = journey.steps.length;
  if (count < minSteps || count > maxSteps) {
    problems.push(problem("step-count", `a journey has ${minSteps} to ${maxSteps} steps`));
  }
  for (const id of duplicates(journey.steps.map(({ id }) => id))) {
    problems.push(problem("step-id", `step id ${id} is used twice`));
  }
  journey.steps.forEach((step, index) => {
    if (index === 0 && step.link === "separate") {
      problems.push(problem("first-separate", "step 1 is what the others are joined to"));
    }
    if (step.by === "pair" && journey.key !== "account") {
      problems.push(problem("by-pair", `${step.id}: "by": "pair" needs the account key`));
    }
    for (const filter of step.where ?? []) {
      problems.push(...fieldProblems(journey, filter.field, step.id));
    }
  });
  return problems;
};

const breakdownProblems = (journey: Journey): ReadonlyArray<JourneyProblem> =>
  journey.breakdowns.flatMap((breakdown) => {
    if (typeof breakdown === "string") return fieldProblems(journey, breakdown, "breakdown");
    if (journey.key === "account" || journey.key === "pair") return [];
    return [problem("experiment-key", "an experiment's variants are a pair's, not the web's")];
  });

/** The question ids a question may lead to, in the order a person can meet them. */
const nextOf = (survey: Survey, question: Question): ReadonlyArray<string> => {
  const index = survey.questions.findIndex(({ id }) => id === question.id);
  const following = survey.questions[index + 1]?.id;
  const ruled = (question.next ?? []).map(({ goto }) => goto);
  return [...ruled, following ?? "end"].filter((id) => id !== "end");
};

const hasCycle = (survey: Survey): boolean => {
  const byId = new Map(survey.questions.map((question) => [question.id as string, question]));
  const visiting = new Set<string>();
  const done = new Set<string>();
  const visit = (id: string): boolean => {
    if (done.has(id)) return false;
    if (visiting.has(id)) return true;
    visiting.add(id);
    const question = byId.get(id);
    const cycle = question !== undefined && nextOf(survey, question).some(visit);
    visiting.delete(id);
    done.add(id);
    return cycle;
  };
  return visit(survey.first);
};

const conditionProblems = (survey: Survey, question: Question): ReadonlyArray<JourneyProblem> => {
  const where = `${survey.id}.${question.id}`;
  return (question.next ?? []).flatMap(({ when }) => {
    const kind = question.kind;
    if ("option" in when) {
      const choice = kind._tag === "Single" || kind._tag === "Multi";
      if (choice && kind.options.includes(when.option)) return [];
      return [problem("next-option", `${where}: no option ${when.option}`)];
    }
    if (kind._tag === "Scale" || kind._tag === "Nps") return [];
    return [problem("next-score", `${where}: atLeast and atMost need a scale or NPS`)];
  });
};

const kindProblems = (survey: Survey, question: Question): ReadonlyArray<JourneyProblem> => {
  const where = `${survey.id}.${question.id}`;
  const kind = question.kind;
  switch (kind._tag) {
    case "Single":
    case "Multi": {
      const problems: Array<JourneyProblem> = [];
      if (kind.options.length < 2)
        problems.push(problem("options", `${where}: two options or more`));
      for (const id of duplicates(kind.options)) {
        problems.push(problem("option-id", `${where}: option ${id} is used twice`));
      }
      const bounded = kind._tag === "Single" || (kind.min >= 1 && kind.min <= kind.max);
      const fits = kind._tag === "Single" || kind.max <= kind.options.length;
      if (!bounded || !fits) problems.push(problem("multi-range", `${where}: min and max`));
      return problems;
    }
    case "Scale":
      return kind.min < kind.max && kind.max - kind.min <= 10
        ? []
        : [problem("scale-range", `${where}: a scale has 2 to 11 points`)];
    case "Nps":
    case "Text":
      return [];
  }
};

const textKeys = (survey: Survey): ReadonlyArray<string> =>
  survey.questions.flatMap((question) => {
    const kind = question.kind;
    const options =
      kind._tag === "Single" || kind._tag === "Multi"
        ? kind.options.map((option) => `${question.text}.${option}`)
        : [];
    return [question.text, ...options];
  });

const surveyProblems = (journey: Journey, catalog: Catalog): ReadonlyArray<JourneyProblem> => {
  const surveys = journey.surveys ?? [];
  const stepIndex = new Map(journey.steps.map(({ id }, index) => [id as string, index]));
  const problems: Array<JourneyProblem> = [];
  for (const id of duplicates(surveys.map(({ id }) => id))) {
    problems.push(problem("survey-id", `survey id ${id} is used twice`));
  }
  for (const survey of surveys) {
    if ("step" in survey.at) {
      if (!stepIndex.has(survey.at.step)) {
        problems.push(problem("survey-step", `${survey.id}: no step ${survey.at.step}`));
      }
    } else {
      const after = stepIndex.get(survey.at.dropOff.after);
      const before = stepIndex.get(survey.at.dropOff.before);
      if (after === undefined || before === undefined || before <= after) {
        problems.push(problem("survey-drop-off", `${survey.id}: "before" is a step after "after"`));
      }
    }
    const ids = survey.questions.map(({ id }) => id as string);
    for (const id of duplicates(ids)) {
      problems.push(problem("question-id", `${survey.id}: question ${id} is used twice`));
    }
    if (!ids.includes(survey.first)) {
      problems.push(problem("survey-first", `${survey.id}: no question ${survey.first}`));
    }
    for (const question of survey.questions) {
      problems.push(...kindProblems(survey, question), ...conditionProblems(survey, question));
      for (const { goto } of question.next ?? []) {
        if (goto !== "end" && !ids.includes(goto)) {
          problems.push(problem("next-question", `${survey.id}.${question.id}: no ${goto}`));
        }
      }
    }
    if (hasCycle(survey)) problems.push(problem("survey-cycle", `${survey.id} can come back`));
    const languages = survey.show.languages ?? Object.keys(catalog);
    for (const language of languages) {
      for (const key of textKeys(survey)) {
        if (catalog[language]?.[key] === undefined) {
          problems.push(problem("text-missing", `${survey.id}: no ${language} text for ${key}`));
        }
      }
    }
  }
  return problems;
};

/** The rules beyond the Schema. A journey with problems is never merged: a test runs this on
 * every file in `journeys/`. */
export const validateJourney = (
  journey: Journey,
  catalog: Catalog,
): ReadonlyArray<JourneyProblem> => {
  const problems: Array<JourneyProblem> = [];
  if (!availableKeys.has(journey.key)) {
    problems.push(problem("key-unavailable", `${journey.key} needs the web events`));
  }
  if (millisOf(journey.window) > maxWindowMillis) {
    problems.push(problem("window", "the window is at most 90 days"));
  }
  problems.push(...stepProblems(journey), ...breakdownProblems(journey));
  problems.push(...surveyProblems(journey, catalog));
  return problems;
};
