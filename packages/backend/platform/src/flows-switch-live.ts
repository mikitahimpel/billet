import { Effect, Layer } from "effect";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { ClaimSwitch, FlowsSwitch } from "@billet/backend-flows/flows-config";

/** The registry keys of the `web-flows` and `web-claim` flags (docs/web-flows.md). */
const webFlowsKey = "web-flows";
const webClaimKey = "web-claim";

/**
 * A visitor, or a buyer who just installed, has no pair to assign, so these flags count only once
 * they are on for everyone: running, not killed, `on` as the default. On every stage, dev
 * included. Flags unreadable: closed.
 */
const onForEveryone = (key: string) =>
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    return flags.current.pipe(
      Effect.map((experiments) =>
        experiments.some(
          (experiment) =>
            experiment.key === key &&
            !experiment.killed &&
            experiment.status === "running" &&
            experiment.default === "on",
        ),
      ),
      Effect.orElseSucceed(() => false),
    );
  });

export const FlowsSwitchLive: Layer.Layer<FlowsSwitch, never, FlagsService> = Layer.effect(
  FlowsSwitch,
  Effect.map(onForEveryone(webFlowsKey), (open) => FlowsSwitch.of({ open })),
);

export const ClaimSwitchLive: Layer.Layer<ClaimSwitch, never, FlagsService> = Layer.effect(
  ClaimSwitch,
  Effect.map(onForEveryone(webClaimKey), (open) => ClaimSwitch.of({ open })),
);
