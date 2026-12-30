import type { JourneyGroup } from "@billet/contracts-admin-api/journeys";
import {
  breakdownName,
  Journey,
  maxSteps,
  minSteps,
  type Survey,
} from "@billet/contracts-journeys/journey";
import { Schema } from "effect";
import { formatDuration, formatInterval, formatNumber, formatPercent } from "../ui/format.ts";

const TOO_FEW = "too few";

export const RANGES = [
  { value: "7", label: "7 days" },
  { value: "30", label: "30 days" },
  { value: "90", label: "90 days" },
  { value: "all", label: "All time" },
] as const;

export const KEYS = [
  { value: "account", label: "People" },
  { value: "pair", label: "Pairs" },
] as const;

export const ORDERS = [
  { value: "strict", label: "In order" },
  { value: "any", label: "Any order" },
] as const;

export const WINDOWS = ["1h", "1d", "7d", "14d", "30d"] as const;

/** What a draft is in the URL: the JSON a file in `journeys/` would hold. */
export type DraftJson = {
  readonly id: string;
  readonly version: number;
  readonly title: string;
  readonly key: string;
  readonly order: string;
  readonly window: string;
  readonly steps: ReadonlyArray<{
    readonly id: string;
    readonly label: string;
    readonly events: ReadonlyArray<string>;
  }>;
  readonly breakdowns: ReadonlyArray<string>;
};

const stepOf = (index: number, event: string) => ({
  id: `step-${index + 1}`,
  label: event,
  events: [event],
});

export const defaultDraft: DraftJson = {
  id: "draft",
  version: 1,
  title: "Draft",
  key: "pair",
  order: "strict",
  window: "7d",
  steps: [stepOf(0, "PairClaimed"), stepOf(1, "NoteSent")],
  breakdowns: ["app_version", "os"],
};

export type DraftState =
  | { readonly _tag: "Ok"; readonly json: DraftJson; readonly journey: Journey }
  | { readonly _tag: "Bad"; readonly message: string };

const decodeJourney = Schema.decodeUnknownExit(Journey);

/** The draft in the URL, or the default without one. The Worker runs `validateJourney`. */
export const draftOf = (text: string | undefined): DraftState => {
  let json: unknown = defaultDraft;
  if (text !== undefined) {
    try {
      json = JSON.parse(text);
    } catch {
      return { _tag: "Bad", message: "The draft in the address is not JSON." };
    }
  }
  const decoded = decodeJourney(json);
  if (decoded._tag === "Failure") {
    return { _tag: "Bad", message: "The draft does not fit the journey Schema." };
  }
  return { _tag: "Ok", json: json as DraftJson, journey: decoded.value };
};

/** The draft's journey, or the default's when the URL's draft does not decode. */
export const draftJourneyOf = (text: string | undefined): Journey => {
  const draft = draftOf(text);
  if (draft._tag === "Ok") return draft.journey;
  return Schema.decodeUnknownSync(Journey)(defaultDraft);
};

const renumbered = (draft: DraftJson, events: ReadonlyArray<string>): DraftJson => ({
  ...draft,
  steps: events.map((event, index) => stepOf(index, event)),
});

const eventsOf = (draft: DraftJson) => draft.steps.map((step) => step.events[0] ?? "");

export const withStep = (draft: DraftJson, index: number, event: string): DraftJson =>
  renumbered(
    draft,
    eventsOf(draft).map((name, at) => (at === index ? event : name)),
  );

export const withoutStep = (draft: DraftJson, index: number): DraftJson =>
  draft.steps.length > minSteps
    ? renumbered(
        draft,
        eventsOf(draft).filter((_, at) => at !== index),
      )
    : draft;

/** Adds the first name of the list not in the draft yet. */
export const withNextStep = (draft: DraftJson, events: ReadonlyArray<string>): DraftJson => {
  const taken = eventsOf(draft);
  const next = events.find((event) => !taken.includes(event));
  return draft.steps.length < maxSteps && next !== undefined
    ? renumbered(draft, [...taken, next])
    : draft;
};

/** The file to add as `packages/contracts/journeys/journeys/<id>.json`. */
export const fileOf = (draft: DraftJson): string => `${JSON.stringify(draft, null, 2)}\n`;

export interface StepRow {
  readonly label: string;
  readonly events: string;
  readonly linked: boolean;
  /** Of step 1, for the bar; null when hidden or counted apart. */
  readonly bar: number | null;
  readonly count: string;
  readonly conversion: string;
  readonly conversionTitle: string | null;
  readonly median: string;
  readonly medianTitle: string | null;
  /** The surveys asked on this step, and on leaving after it. */
  readonly surveys: ReadonlyArray<string>;
}

const platformLabels = { ios: "iOS", web: "the web" } as const;

const surveyNote = (journey: Journey, survey: Survey): string => {
  const at = survey.at;
  const label = (id: string) => journey.steps.find((step) => step.id === id)?.label ?? id;
  const when =
    "step" in at
      ? `asked ${at.delay === undefined ? "after this step" : `${at.delay} after this step`}`
      : `asked on leaving: no "${label(at.dropOff.before)}" within ${at.dropOff.within}`;
  const platforms = survey.show.platforms.map((platform) => platformLabels[platform]).join(" and ");
  return `Survey ${survey.id}, ${when}, ${survey.show.sample}% on ${platforms}`;
};

/** Per step id, the notes of the surveys tied to it. */
export const surveysByStep = (journey: Journey): ReadonlyMap<string, ReadonlyArray<string>> => {
  const notes = new Map<string, Array<string>>();
  for (const survey of journey.surveys ?? []) {
    const stepId = "step" in survey.at ? survey.at.step : survey.at.dropOff.after;
    const list = notes.get(stepId) ?? [];
    list.push(surveyNote(journey, survey));
    notes.set(stepId, list);
  }
  return notes;
};

/** One group's steps as rows: counts, conversion from the step before and median times. */
export const stepRows = (journey: Journey, group: JourneyGroup): ReadonlyArray<StepRow> => {
  const top = Math.max(1, group.steps[0]?.count ?? 0);
  const surveys = surveysByStep(journey);
  return group.steps.map((step, index) => {
    const first = index === 0;
    const from = step.fromPrevious;
    const hidden = step.count === null;
    const definition = journey.steps[index];
    const base = {
      label: `${index + 1}. ${step.label}`,
      events: definition?.events.join(", ") ?? "",
      linked: step.linked,
      count: hidden ? TOO_FEW : formatNumber(step.count, 0),
      surveys: surveys.get(step.id) ?? [],
    };
    if (!step.linked) {
      return {
        ...base,
        bar: null,
        conversion: hidden ? TOO_FEW : `${formatPercent(step.ratioToPrevious)} as many`,
        conversionTitle: "Counted apart: not the same people as the step before",
        median: "—",
        medianTitle: null,
      };
    }
    return {
      ...base,
      bar: hidden ? null : (step.count ?? 0) / top,
      conversion: first ? "—" : from === null ? TOO_FEW : formatPercent(from.share),
      conversionTitle:
        first || from === null
          ? null
          : `95% interval ${formatInterval(from)}; ${formatPercent(step.fromFirst)} of step 1`,
      median: first ? "—" : hidden ? TOO_FEW : formatDuration(step.medianFromPrevious),
      medianTitle: first || hidden ? null : `${formatDuration(step.medianFromFirst)} from step 1`,
    };
  });
};

export const unitNoun = (journey: Journey): string =>
  journey.key === "pair" ? "Pairs" : journey.key === "account" ? "People" : "Visits";

export const groupTitle = (group: JourneyGroup): string => group.value ?? "Everyone";

/** How many did step 1, and how many of them may still go on. */
export const enteredText = (journey: Journey, group: JourneyGroup): string => {
  const noun = unitNoun(journey).toLowerCase();
  if (group.entered === null) return `Under 5 ${noun}: too few`;
  const open = group.stillOpen ?? 0;
  const still = open === 0 ? "" : `; ${formatNumber(open, 0)} still inside the window`;
  return `${formatNumber(group.entered, 0)} ${noun} did step 1${still}`;
};

/** A line that says how the journey is counted. */
export const howText = (journey: Journey): string => {
  const order = journey.order === "strict" ? "each step after the one before" : "in any order";
  return `${unitNoun(journey)}, ${order}, within ${journey.window} of step 1.`;
};

export const breakdownOptions = (journey: Journey) =>
  journey.breakdowns.map((breakdown) => {
    const name = breakdownName(breakdown);
    return { value: name, label: name.replace("experiment:", "Experiment: ") };
  });
