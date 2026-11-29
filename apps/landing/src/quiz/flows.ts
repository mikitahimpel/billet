import { inviteCodeAlphabet } from "@billet/contracts-domain/ids";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json";
import { Flow } from "@billet/contracts-flows/flow";
import { offerById } from "@billet/contracts-flows/offers";
import { validateFlow } from "@billet/contracts-flows/validate-flow";
import { Schema } from "effect";
import { appStoreUrl } from "../config";

/** What the page hands its script: the decoded flow, its offer's plans and the app's links. */
export interface QuizData {
  readonly mode: "first" | "partner";
  readonly flow: Flow;
  readonly plans: ReadonlyArray<{ plan: string; price: string; trialDays: number }>;
  readonly appStoreUrl: string;
  readonly codeAlphabet: string;
}

/** A flow that fails its Schema or validateFlow stops the build, so no broken flow is served. */
const published = (json: unknown): Flow => {
  const flow = Schema.decodeUnknownSync(Flow)(json);
  const problems = validateFlow(flow);
  if (problems.length > 0) {
    const lines = problems.map((problem) => `${problem.step ?? "flow"}: ${problem.message}`);
    throw new Error(`Flow ${flow.slug} cannot be published:\n${lines.join("\n")}`);
  }
  return flow;
};

export const flows: ReadonlyArray<Flow> = [published(couplesQuiz)];

export const quizData = (flow: Flow, mode: QuizData["mode"]): QuizData => {
  const offer = flow.steps.find((step) => step._tag === "Paywall")?.offer;
  const plans = offer === undefined ? [] : offerById[offer].plans;
  return {
    mode,
    flow,
    plans: plans.map(({ plan, price, trialDays }) => ({ plan, price, trialDays })),
    appStoreUrl,
    codeAlphabet: inviteCodeAlphabet,
  };
};
