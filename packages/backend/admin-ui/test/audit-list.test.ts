import type { ExperimentKey } from "@billet/contracts-domain/flags";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { describe, expect, it } from "vitest";
import { mergeAudit, visibleAudit } from "../src/audit/audit-list.ts";
import type { StatusChange } from "@billet/contracts-admin-api/operations";
import { type FlagChange } from "@billet/contracts-domain/flag-config";

const flagChange = (overrides: Partial<FlagChange> = {}): FlagChange => ({
  id: 1,
  key: "home-layout" as ExperimentKey,
  at: 3_000,
  by: "owner@example.com",
  action: "edit",
  before: { exposure: 50 },
  after: { exposure: 80 },
  ...overrides,
});

const statuses: ReadonlyArray<StatusChange> = [
  {
    version: 2,
    at: 4_000,
    by: "owner@example.com",
    status: { maintenance: { active: true } },
  },
  { version: 1, at: 1_000, by: "teammate@example.com", status: { maintenance: { active: false } } },
];

describe("mergeAudit", () => {
  const rows = mergeAudit(
    [
      flagChange(),
      flagChange({ id: 2, at: 2_000, action: "override", pairId: "p-1" as PairId, before: null }),
    ],
    statuses,
  );

  it("puts every change in one list, newest first", () => {
    expect(rows.map((row) => row.subject)).toEqual([
      "status v2",
      "home-layout",
      "home-layout",
      "status v1",
    ]);
  });

  it("tells a pair override from a flag edit and names the changed fields", () => {
    expect(rows[1]).toMatchObject({ area: "flag", detail: "exposure" });
    expect(rows[2]).toMatchObject({ area: "pair", pairId: "p-1" });
  });

  it("reads each status against the one before, the first against the normal one", () => {
    expect(rows[0]?.detail).toBe("Maintenance on");
    expect(rows[3]?.detail).toBe("Saved with no changes");
  });

  it("filters by area and by the words of the query", () => {
    const view = { query: "", area: "pair", column: "at", direction: "descending" } as const;
    expect(visibleAudit(rows, view).map((row) => row.id)).toEqual(["flag-2"]);
    expect(
      visibleAudit(rows, { ...view, area: "all", query: "teammate" }).map((row) => row.id),
    ).toEqual(["status-1"]);
  });
});
