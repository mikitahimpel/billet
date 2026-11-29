import { Schema } from "effect";
import type { Answers } from "./answers.ts";
import type { Flow, Step, StepId } from "./flow.ts";
import { nextStep } from "./scoring.ts";

/** The ranges the age question offers. Labels name ranges only, so none hints at which passes. */
export const AgeBand = Schema.Literals(["under-13", "13-15", "16-17", "18+"]);
export type AgeBand = typeof AgeBand.Type;

export const ageBandLabels: Readonly<Record<AgeBand, string>> = {
  "under-13": "Under 13",
  "13-15": "13 to 15",
  "16-17": "16 to 17",
  "18+": "18 or older",
};

export interface AgeAccess {
  /** False ends the run on the spot, with nothing stored. */
  readonly continues: boolean;
  /** May the answers be kept, with consent, and so be counted, compared or put into a link. */
  readonly keepsAnswers: boolean;
  /** May see the partner step and the comparison with a partner. */
  readonly compares: boolean;
  readonly pays: boolean;
  /** May an ad pixel fire or ad data be shared, still only with consent where the law asks. */
  readonly adData: boolean;
}

/**
 * The owner's rule "from 16" (docs/web-flows.md#age): payment only from 18; 16 and 17 get the
 * whole quiz and the comparison but no paywall; 13 to 15 see only their own answers read back;
 * under 13 ends the run. No ad data under 18.
 */
export const ageAccess = (band: AgeBand): AgeAccess => {
  switch (band) {
    case "under-13":
      return { continues: false, keepsAnswers: false, compares: false, pays: false, adData: false };
    case "13-15":
      return { continues: true, keepsAnswers: false, compares: false, pays: false, adData: false };
    case "16-17":
      return { continues: true, keepsAnswers: true, compares: true, pays: false, adData: false };
    case "18+":
      return { continues: true, keepsAnswers: true, compares: true, pays: true, adData: true };
  }
};

export const stepAllowed = (step: Step, access: AgeAccess): boolean => {
  switch (step._tag) {
    case "Paywall":
    case "Success":
      return access.pays;
    case "InvitePartner":
      return access.compares;
    case "Intro":
    case "Info":
    case "SingleChoice":
    case "MultiChoice":
    case "Scale":
    case "AgeCheck":
    case "Result":
    case "GetTheApp":
      return access.continues;
  }
};

/**
 * The step a run lands on when it heads for `id`: refused steps are passed over, a Paywall by its
 * skip, any other by its way on. A valid flow has no cycle, so this ends; `undefined` means the
 * run ends here.
 */
export const landingStep = (
  flow: Flow,
  id: StepId,
  answers: Answers,
  access: AgeAccess,
): StepId | undefined => {
  if (!access.continues) return undefined;
  const byId = new Map(flow.steps.map((step) => [step.id, step]));
  let current: StepId | undefined = id;
  for (let hops = 0; current !== undefined && hops <= flow.steps.length; hops += 1) {
    const step = byId.get(current);
    if (step === undefined) return undefined;
    if (stepAllowed(step, access)) return current;
    current = step._tag === "Paywall" ? step.skip.to : nextStep(step, answers);
  }
  return undefined;
};
