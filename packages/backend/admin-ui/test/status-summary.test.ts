import type { AppStatus } from "@billet/contracts-http-api/status";
import { describe, expect, it } from "vitest";
import { statusSummary } from "../src/maintenance/status-summary.ts";

const normal: AppStatus = { maintenance: { active: false } };

describe("statusSummary", () => {
  it("names only what changed against the status before", () => {
    const next: AppStatus = { ...normal, minVersion: "1.4", analytics: { enabled: false } };
    expect(statusSummary(next, normal)).toBe("min version 1.4 · analytics off");
    expect(statusSummary(normal, next)).toBe("min version removed · analytics on");
  });

  it("names every part that is not the default when there is nothing before", () => {
    const resting: AppStatus = {
      maintenance: { active: true, message: { key: "maintenance.db", text: "Moving shelves" } },
    };
    expect(statusSummary(resting, null)).toBe("Maintenance on · message “Moving shelves”");
  });

  it("says so when a save changed nothing", () => {
    expect(statusSummary(normal, normal)).toBe("Saved with no changes");
  });
});
