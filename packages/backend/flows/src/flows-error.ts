import { Data } from "effect";
import type { FlowProblem } from "@billet/contracts-flows/validate-flow";

/** Storage or a provider could not answer. `reason` is a fixed label. */
export class FlowsUnavailable extends Data.TaggedError("FlowsUnavailable")<{
  readonly reason: string;
  /** What failed underneath, for the one log line at the edge. Never sent to a client. */
  readonly cause?: unknown;
}> {}

/** The flow, version, run, link, checkout or code is unknown, expired or not published. */
export class FlowNotFound extends Data.TaggedError("FlowNotFound")<{}> {}

/** The request does not fit the flow it names; `message` says how, for the page's developer. */
export class FlowInvalid extends Data.TaggedError("FlowInvalid")<{ readonly message: string }> {}

/** The run's age answer does not allow this (docs/web-flows.md#age), or the account is a minor. */
export class FlowNotAllowed extends Data.TaggedError("FlowNotAllowed")<{}> {}

/** No checkout provider on this stage. */
export class FlowNotOnSale extends Data.TaggedError("FlowNotOnSale")<{}> {}

/** The checkout is not paid, or it is claimed already. */
export class FlowNotReady extends Data.TaggedError("FlowNotReady")<{}> {}

/** The web subscription belongs to another account. */
export class FlowTaken extends Data.TaggedError("FlowTaken")<{}> {}

/** A create under a slug that is taken. */
export class FlowExists extends Data.TaggedError("FlowExists")<{ readonly slug: string }> {}

/** A save against a revision that is no longer current. */
export class FlowConflict extends Data.TaggedError("FlowConflict")<{
  readonly slug: string;
  readonly current: number;
}> {}

/** A publish of a draft that `validateFlow` refuses. */
export class FlowHasProblems extends Data.TaggedError("FlowHasProblems")<{
  readonly problems: ReadonlyArray<FlowProblem>;
}> {}
