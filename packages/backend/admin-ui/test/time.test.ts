import { describe, expect, it } from "vitest";
import { relativeTime } from "../src/ui/time.ts";

const now = Date.UTC(2026, 10, 29, 12);
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

describe("relativeTime", () => {
  it.each([
    [now - 10_000, "just now"],
    [now - 5 * MINUTE, "5 minutes ago"],
    [now - HOUR, "1 hour ago"],
    [now - DAY, "yesterday"],
    [now + DAY, "tomorrow"],
    [now - 3 * DAY, "3 days ago"],
    [now + 2 * HOUR, "in 2 hours"],
    [Date.UTC(2026, 9, 1), "on Oct 1"],
    [Date.UTC(2025, 9, 1), "on Oct 1, 2025"],
  ])("reads %s as %s", (at, text) => {
    expect(relativeTime(at, now)).toBe(text);
  });

  it("says never for a time that is not there", () => {
    expect(relativeTime(null, now)).toBe("never");
  });
});
