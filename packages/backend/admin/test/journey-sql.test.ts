import { describe, expect, it } from "vitest";
import { journeyRowsOf, journeyRowsSql, perGroupCap } from "../src/journey-sql.ts";

describe("journeyRowsSql", () => {
  it("reads only the journey's names and days, after the page key", () => {
    const sql = journeyRowsSql(
      { names: ["AppOpened", "NoteSent"], from: "2026-12-01", to: "2026-12-30" },
      "a|b'c",
    );
    expect(sql).toContain("name IN ('AppOpened', 'NoteSent')");
    expect(sql).toContain("day >= '2026-12-01' AND day <= '2026-12-30'");
    expect(sql).toContain("k > 'a|b''c'");
    expect(sql).toContain(`rn <= ${perGroupCap}`);
  });

  it("has no lower day for all time", () => {
    expect(
      journeyRowsSql({ names: ["AppOpened"], from: null, to: "2026-12-30" }, ""),
    ).not.toContain("day >=");
  });
});

describe("journeyRowsOf", () => {
  it("turns Basin's strings into numbers and the pair hash into its id", () => {
    const [row] = journeyRowsOf(
      [
        {
          ts: "1700000000000",
          name: "NoteSent",
          detail: "",
          analytics_id: "a1",
          pair_ref: "ref",
          app_version: "",
          os: "",
          source: "server",
          rn: String(perGroupCap),
        },
      ],
      (ref) => `pair-of-${ref}`,
    );
    expect(row).toMatchObject({
      at: 1_700_000_000_000,
      pairId: "pair-of-ref",
      platform: "ios",
      capped: true,
    });
  });
});
