import { Flow } from "@billet/contracts-flows/flow";
import { type FlowProblem, validateFlow } from "@billet/contracts-flows/validate-flow";
import { Result, Schema } from "effect";

/** What the editor's text is: not JSON or not a flow (with why), or a flow with its problems. */
export type FlowCheck =
  | { readonly _tag: "Unreadable"; readonly message: string }
  | {
      readonly _tag: "Checked";
      readonly flow: Flow;
      readonly problems: ReadonlyArray<FlowProblem>;
    };

/** Long enough to name the field, short enough for the line under the editor. */
const MESSAGE_MAX = 400;

const decodeFlow = Schema.decodeUnknownResult(Flow);

/** The same checks the Worker runs: the Schema on save, `validateFlow` before a publish. */
export const checkFlowText = (text: string): FlowCheck => {
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch (error) {
    const why = error instanceof Error ? error.message : "it doesn't parse";
    return { _tag: "Unreadable", message: `Not JSON: ${why}`.slice(0, MESSAGE_MAX) };
  }
  const decoded = decodeFlow(parsed);
  if (Result.isFailure(decoded)) {
    const message = `Not a flow: ${decoded.failure.message}`.slice(0, MESSAGE_MAX);
    return { _tag: "Unreadable", message };
  }
  return { _tag: "Checked", flow: decoded.success, problems: validateFlow(decoded.success) };
};

/** The editor's text for a definition: two-space JSON, as the couples quiz is written. */
export const flowText = (flow: unknown): string => JSON.stringify(flow, null, 2);

export interface ProblemGroup {
  /** Null for the flow as a whole. */
  readonly step: string | null;
  readonly messages: ReadonlyArray<string>;
}

/** Problems by step, in the flow's step order, the whole-flow ones first. */
export const problemsByStep = (
  flow: Flow,
  problems: ReadonlyArray<FlowProblem>,
): ReadonlyArray<ProblemGroup> => {
  const order = [null, ...flow.steps.map((step) => step.id as string)];
  const known = new Set(order);
  const steps = [...order, ...problems.map(({ step }) => step).filter((step) => !known.has(step))];
  return [...new Set(steps)]
    .map((step) => ({
      step,
      messages: problems.filter((problem) => problem.step === step).map(({ message }) => message),
    }))
    .filter(({ messages }) => messages.length > 0);
};
