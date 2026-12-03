import { Context, Effect, Layer } from "effect";
import { FlowNotFound } from "./flows-error.ts";

export interface FlowsSettings {
  /** The public site the success and back links lead to, such as `https://ourio.app`. */
  readonly siteOrigin: string;
}

export class FlowsConfig extends Context.Service<FlowsConfig, FlowsSettings>()(
  "@billet/backend-flows/FlowsConfig",
) {}

/**
 * Whether web flows are served at all: the `web-flows` flag, on for everyone. Off, every flow
 * route answers 404, so nothing of a flow is reachable until the owner turns it on.
 */
export class FlowsSwitch extends Context.Service<
  FlowsSwitch,
  { readonly open: Effect.Effect<boolean> }
>()("@billet/backend-flows/FlowsSwitch") {
  static readonly fixed = (open: boolean) =>
    Layer.succeed(FlowsSwitch, FlowsSwitch.of({ open: Effect.succeed(open) }));
}

/**
 * Whether the app may take a claim code: the `web-claim` flag, on for everyone, besides the
 * `web-flows` switch. A buyer who just installed has no pair, so a pair's flags can't say.
 */
export class ClaimSwitch extends Context.Service<
  ClaimSwitch,
  { readonly open: Effect.Effect<boolean> }
>()("@billet/backend-flows/ClaimSwitch") {
  static readonly fixed = (open: boolean) =>
    Layer.succeed(ClaimSwitch, ClaimSwitch.of({ open: Effect.succeed(open) }));
}

/** Fails with `FlowNotFound` while the switch is off. */
export const requireOpen = (flowsSwitch: { readonly open: Effect.Effect<boolean> }) =>
  Effect.flatMap(flowsSwitch.open, (open) =>
    open ? Effect.void : Effect.fail(new FlowNotFound()),
  );
