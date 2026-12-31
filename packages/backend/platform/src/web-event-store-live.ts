import { Effect, Layer } from "effect";
import { WebEventStore } from "@billet/backend-metrics/web-event-store";
import { spanMethods } from "@billet/backend-observability/span-methods";
import type { EventStream } from "./worker-env.ts";

/** Without the stream bound (a local test Worker, a deploy without Basin) nothing is sent. */
export const WebEventStoreLive = (stream: EventStream | undefined): Layer.Layer<WebEventStore> =>
  stream === undefined
    ? WebEventStore.silent
    : Layer.succeed(
        WebEventStore,
        spanMethods("WebEventStore", {
          append: (records) =>
            records.length === 0
              ? Effect.void
              : Effect.tryPromise(() => stream.send(records)).pipe(
                  Effect.catchCause(() => Effect.logWarning("web events not sent to basin")),
                ),
        }),
      );
