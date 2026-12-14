import type { EventRecord } from "@billet/backend-metrics/event-store";
import type { EventStream } from "../src/worker-env.ts";

/**
 * What the test Worker sent to Basin, in order. Tests and the Worker share this module, so a test
 * reads here what a real deploy would find in `analytics.events`.
 */
export const recordedEvents: Array<EventRecord> = [];

export const recordingStream: EventStream = {
  send: (records) => {
    recordedEvents.push(...(records as ReadonlyArray<EventRecord>));
    return Promise.resolve();
  },
};
