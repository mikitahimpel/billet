import { Result } from "effect";
import { describe, expect, it } from "vitest";
import { formOf, pairedSinceAt, readForm } from "../src/flags/flag-form.ts";
import { config } from "./fixtures.ts";

describe("readForm", () => {
  it("reads an untouched form back as the same configuration", () => {
    const read = readForm(formOf(config));
    expect(Result.isSuccess(read) && read.success).toEqual(config);
  });

  it("leaves blank targeting out and keeps the rules given", () => {
    const form = {
      ...formOf(config),
      minAppVersion: " 1.4 ",
      ageBands: ["18+" as const],
      pairedSince: "2026-11-05T09:30Z",
      pairIds: "p1\n\n p2 \n",
    };
    const read = readForm(form);
    expect(Result.isSuccess(read) && read.success.targeting).toEqual({
      minAppVersion: "1.4",
      ageBands: ["18+"],
      pairedSince: "2026-11-05T09:30Z",
      pairIds: ["p1", "p2"],
    });
  });

  it("refuses with one problem per field, at its path", () => {
    const form = {
      ...formOf(config),
      exposure: "abc",
      minAppVersion: "one",
      weights: { classic: "1.5", immersive: "2" },
    };
    const read = readForm(form);
    expect(Result.isFailure(read)).toBe(true);
    const paths = Result.isFailure(read) ? read.failure.map((problem) => problem.path) : [];
    expect(paths).toEqual(
      expect.arrayContaining(["exposure", "targeting.minAppVersion", "weights.classic"]),
    );
  });

  it("refuses exposure over 100 with the contract's rule", () => {
    expect(Result.isFailure(readForm({ ...formOf(config), exposure: "101" }))).toBe(true);
  });
});

describe("pairedSinceAt", () => {
  it("is the minute in UTC with a Z", () => {
    expect(pairedSinceAt(Date.UTC(2026, 10, 29, 9, 30, 45))).toBe("2026-11-29T09:30Z");
  });
});
