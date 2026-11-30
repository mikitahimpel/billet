import { Cause, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { describe, expect, it } from "vitest";
import { AdminApiError, writeFailureText } from "../src/ui/admin-http.ts";
import { failedStatus } from "../src/ui/states.ts";

const failedWith = (status: number) =>
  AsyncResult.failure<unknown, unknown>(Cause.fail(new AdminApiError({ status })));

describe("failedStatus", () => {
  it("is the status of the first failure", () => {
    const loaded = AsyncResult.success<unknown, unknown>(1);
    expect(failedStatus(loaded, failedWith(503), failedWith(403))).toBe(503);
  });

  it("is null when nothing failed", () => {
    expect(failedStatus(AsyncResult.initial(), AsyncResult.success(1))).toBeNull();
  });

  it("is null for a failure that isn't the Worker's answer", () => {
    class Offline extends Schema.TaggedError<Offline>()("Offline", {}) {}
    const other = AsyncResult.failure<unknown, unknown>(Cause.fail(new Offline()));
    expect(failedStatus(other)).toBeNull();
  });
});

describe("writeFailureText", () => {
  it.each([
    [0, "Can't reach the server"],
    [403, "Not authorised"],
    [503, "D1 may be down"],
    [500, "HTTP 500"],
  ])("names why a write with status %i failed", (status, words) => {
    expect(writeFailureText(status)).toContain(words);
  });
});
