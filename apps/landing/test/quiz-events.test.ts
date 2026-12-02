import type { SendEventsRequest } from "@billet/contracts-flows/web-api";
import { describe, expect, it } from "vitest";
import { eventQueue, type RunPlace, type StepEventItem } from "../src/quiz/quiz-events";

const place = {
  run: "a".repeat(32),
  slug: "couples",
  version: 1,
} as RunPlace;

const viewed = (step: string): StepEventItem => ({
  step: step as StepEventItem["step"],
  event: "viewed",
});

const recorder = () => {
  const sent: Array<{ request: SendEventsRequest; keepalive: boolean }> = [];
  const send = (request: SendEventsRequest, keepalive: boolean) => {
    sent.push({ request, keepalive });
    return Promise.resolve();
  };
  return { sent, send };
};

describe("the step counts a run sends", () => {
  it("holds every event until the age is answered", () => {
    const { sent, send } = recorder();
    const queue = eventQueue(place, send);
    queue.add(viewed("intro"));
    queue.flush(null);
    expect(sent).toEqual([]);
    queue.flush("18+");
    expect(sent).toHaveLength(1);
    expect(sent[0]!.request).toMatchObject({ ...place, age: "18+" });
    expect(sent[0]!.request.events).toEqual([viewed("intro")]);
    expect(queue.pendingCount()).toBe(0);
  });

  it("drops everything, now and later, for an age under 16", () => {
    const { sent, send } = recorder();
    const queue = eventQueue(place, send);
    queue.add(viewed("intro"));
    queue.flush("13-15");
    queue.add(viewed("result"));
    queue.flush("13-15");
    expect(sent).toEqual([]);
    expect(queue.pendingCount()).toBe(0);
  });

  it("sends at most 200 events in one request and keeps the rest", () => {
    const { sent, send } = recorder();
    const queue = eventQueue(place, send);
    for (let index = 0; index < 250; index += 1) queue.add(viewed("intro"));
    queue.flush("16-17", true);
    expect(sent[0]!.request.events).toHaveLength(200);
    expect(sent[0]!.keepalive).toBe(true);
    expect(queue.pendingCount()).toBe(50);
  });
});
