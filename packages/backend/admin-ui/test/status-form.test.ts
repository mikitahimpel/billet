import type { AppStatus } from "@billet/contracts-http-api/status";
import { Result } from "effect";
import { describe, expect, it } from "vitest";
import {
  confirmLabel,
  confirmTitle,
  formOf,
  readForm,
  weightOf,
} from "../src/maintenance/status-form.ts";
import { decodeStoredStatus } from "../src/maintenance/status-api.ts";
import { statusRows } from "../src/maintenance/status-history.ts";

const normal: AppStatus = { maintenance: { active: false } };
const resting: AppStatus = {
  maintenance: {
    active: true,
    message: { key: "maintenance.db", text: "Moving shelves" },
    until: "2026-11-30T10:00:15Z",
  },
  minVersion: "1.2",
};

describe("readForm", () => {
  it("reads back the status it was filled from, keeping an untouched instant to the second", () => {
    expect(readForm(formOf(resting), resting)).toEqual(Result.succeed(resting));
    expect(readForm(formOf(normal), normal)).toEqual(Result.succeed(normal));
  });

  it("sends no message or notice for blank text, and analytics only when off", () => {
    const form = { ...formOf(resting), messageText: "  ", analytics: false, until: "" };
    expect(readForm(form, resting)).toEqual(
      Result.succeed({
        maintenance: { active: true },
        minVersion: "1.2",
        analytics: { enabled: false },
      }),
    );
  });

  it("names the field the Schema refuses", () => {
    const form = { ...formOf(normal), minVersion: "one", noticeText: "Hi", noticeKey: "Bad Key" };
    const read = readForm(form, normal);
    const paths = Result.isFailure(read) ? read.failure.map((problem) => problem.path) : [];
    expect(paths).toEqual(expect.arrayContaining(["minVersion", "notice.key"]));
  });
});

describe("weightOf", () => {
  it("asks before a maintenance switch or turning analytics off", () => {
    const on = weightOf(normal, { ...normal, maintenance: { active: true } });
    expect(confirmTitle(on)).toBe("Turn maintenance on for everyone?");
    expect(confirmLabel(on)).toBe("Turn maintenance on");
    const both = weightOf(resting, { ...normal, analytics: { enabled: false } });
    expect(confirmTitle(both)).toBe("Turn maintenance off and turn product analytics off?");
    expect(confirmLabel(both)).toBe("Save both");
    expect(weightOf(normal, { ...normal, minVersion: "1.3" })).toEqual({
      turnOn: false,
      turnOff: false,
      analyticsOff: false,
    });
  });
});

describe("statusRows", () => {
  it("reads each save against the one before, the first against the normal status", () => {
    const rows = statusRows([
      { version: 2, at: 2, by: "a", status: resting },
      { version: 1, at: 1, by: "b", status: normal },
    ]);
    expect(rows[0]?.summary).toMatch(
      /^Maintenance on · until .+ · message “Moving shelves” · min version 1\.2$/,
    );
    expect(rows[1]?.summary).toBe("Saved with no changes");
  });
});

describe("StoredStatus", () => {
  it("decodes a status that was never saved, whose who and when the Worker sends as null", () => {
    const never = { status: normal, version: 0, updatedAt: null, updatedBy: null };
    expect(decodeStoredStatus(never)).toEqual(Result.succeed({ status: normal, version: 0 }));
  });
});
