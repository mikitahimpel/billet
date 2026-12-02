import couplesQuiz from "@billet/contracts-flows/couples-quiz.json";
import { Flow } from "@billet/contracts-flows/flow";
import { offerById } from "@billet/contracts-flows/offers";
import { validateFlow } from "@billet/contracts-flows/validate-flow";
import { Schema } from "effect";
import { appStoreUrl } from "../config";

/**
 * The API the quiz pages talk to, read when the site is built. Unset, no quiz page and no quiz
 * section of the privacy policy or terms is built: the landing workflow leaves it unset, so a
 * merge to main publishes none of it (docs/web-flows.md#the-public-runtime-astro-or-effect-ui).
 */
const apiOrigin = (process.env["WEB_FLOWS_API"] ?? "").replace(/\/+$/, "");

export const quizPagesBuilt = apiOrigin !== "";

export type QuizMode = "first" | "partner" | "done";

/** What a quiz page hands its script. The steps come from the API, so a publish needs no deploy. */
export interface QuizData {
  readonly mode: QuizMode;
  readonly slug: string;
  readonly apiOrigin: string;
  readonly plans: ReadonlyArray<{ plan: string; price: string; trialDays: number }>;
  readonly appStoreUrl: string;
}

/**
 * The copy of each flow the site knows, for the intro's first paint and its title. A flow that
 * fails its Schema or validateFlow stops the build.
 */
const bundled = (json: unknown): Flow => {
  const flow = Schema.decodeUnknownSync(Flow)(json);
  const problems = validateFlow(flow);
  if (problems.length > 0) {
    const lines = problems.map((problem) => `${problem.step ?? "flow"}: ${problem.message}`);
    throw new Error(`Flow ${flow.slug} is not valid:\n${lines.join("\n")}`);
  }
  return flow;
};

export const quizFlows: ReadonlyArray<Flow> = quizPagesBuilt ? [bundled(couplesQuiz)] : [];

export const introOf = (flow: Flow) => {
  const intro = flow.steps.find((step) => step.id === flow.first);
  return intro?._tag === "Intro"
    ? { title: intro.title, body: intro.body }
    : { title: "Couple quiz", body: "" };
};

export const quizData = (flow: Flow, mode: QuizMode): QuizData => {
  const offer = flow.steps.find((step) => step._tag === "Paywall")?.offer;
  const plans = offer === undefined ? [] : offerById[offer].plans;
  return {
    mode,
    slug: flow.slug,
    apiOrigin,
    plans: plans.map(({ plan, price, trialDays }) => ({ plan, price, trialDays })),
    appStoreUrl,
  };
};
