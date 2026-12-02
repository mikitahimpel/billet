import { Effect, Layer } from "effect";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { FlowsSwitch } from "@billet/backend-flows/flows-config";

/** The registry key of the `web-flows` flag (docs/web-flows.md). */
const webFlowsKey = "web-flows";

/**
 * A visitor has no pair to assign, so the flag counts only once it is on for everyone: running,
 * not killed, `on` as the default. On every stage, dev included. Flags unreadable: closed.
 */
export const FlowsSwitchLive: Layer.Layer<FlowsSwitch, never, FlagsService> = Layer.effect(
  FlowsSwitch,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    return FlowsSwitch.of({
      open: flags.current.pipe(
        Effect.map((experiments) =>
          experiments.some(
            ({ key, killed, status, default: variant }) =>
              key === webFlowsKey && !killed && status === "running" && variant === "on",
          ),
        ),
        Effect.orElseSucceed(() => false),
      ),
    });
  }),
);
