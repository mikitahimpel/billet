import { type AgeBand } from "@billet/contracts-flows/age";
import type { SendEventsRequest } from "@billet/contracts-flows/web-api";
import { ageAccess } from "@billet/contracts-flows/age-rules";

/**
 * The step counts a run sends. Nothing leaves the page before the age answer, and nothing ever
 * for a range that may not keep answers: until then events wait here, and an answer under 16
 * drops them (docs/web-flows.md#age). The server drops repeats, so a resend after a failure is
 * harmless.
 */

export type StepEventItem = SendEventsRequest["events"][number];

export type RunPlace = Pick<SendEventsRequest, "run" | "slug" | "version">;

type Sender = (request: SendEventsRequest, keepalive: boolean) => Promise<unknown>;

/** The Worker takes at most this many events in one request. */
const MAX_EVENTS_PER_REQUEST = 200;

export const eventQueue = (place: RunPlace, send: Sender) => {
  let pending: ReadonlyArray<StepEventItem> = [];
  let refused = false;

  const add = (item: StepEventItem) => {
    if (!refused) pending = [...pending, item];
  };

  /** Sends what waits once the age allows it; `keepalive` when the page is going away. */
  const flush = (age: AgeBand | null, keepalive = false) => {
    if (age === null || refused || pending.length === 0) return;
    if (!ageAccess(age).keepsAnswers) {
      refused = true;
      pending = [];
      return;
    }
    const batch = pending.slice(0, MAX_EVENTS_PER_REQUEST);
    pending = pending.slice(batch.length);
    const request: SendEventsRequest = { ...place, age, events: batch };
    void send(request, keepalive);
  };

  return { add, flush, pendingCount: () => pending.length };
};

export type EventQueue = ReturnType<typeof eventQueue>;
