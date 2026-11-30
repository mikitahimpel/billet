import { describe, expect, it } from "vitest";
import { latestArrived } from "../src/ui/conflict.ts";

describe("latestArrived", () => {
  it("waits for the version the 409 named", () => {
    expect(latestArrived(3, 3, 4)).toBe(false);
    expect(latestArrived(4, 3, 4)).toBe(true);
    expect(latestArrived(5, 3, 4)).toBe(true);
  });

  it("without a named version, waits for anything newer than the form's base", () => {
    expect(latestArrived(3, 3, null)).toBe(false);
    expect(latestArrived(4, 3, null)).toBe(true);
  });
});
