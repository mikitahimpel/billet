import { readdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { journeys, journeyTexts } from "../src/journey-catalog.ts";
import { validateJourney } from "../src/validate-journey.ts";

const folder = fileURLToPath(new URL("../journeys/", import.meta.url));

describe("the journey catalog", () => {
  it("imports every file in journeys/, each named after its id", () => {
    const files = readdirSync(folder)
      .filter((name) => name.endsWith(".json"))
      .map((name) => name.replace(/\.json$/, ""))
      .toSorted();
    expect(journeys.map(({ id }) => id).toSorted()).toEqual(files);
  });

  it.each(journeys.map((journey) => [journey.id, journey] as const))(
    "%s has no problems",
    (_, journey) => {
      expect(validateJourney(journey, journeyTexts)).toEqual([]);
    },
  );

  it("has the same text keys in every language", () => {
    const [first, ...rest] = Object.values(journeyTexts);
    for (const other of rest) {
      expect(Object.keys(other ?? {}).toSorted()).toEqual(Object.keys(first ?? {}).toSorted());
    }
  });
});
