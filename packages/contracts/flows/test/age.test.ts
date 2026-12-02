import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { AgeBand } from "../src/age.ts";
import { StepId } from "../src/flow.ts";
import { alex } from "./answers-fixtures.ts";
import { couplesQuiz } from "./couples-quiz.ts";
import { ageAccess, ageBandLabels, landingStep } from "../src/age-rules.ts";

const id = Schema.decodeUnknownSync(StepId);
const land = (band: AgeBand, to: string) => landingStep(couplesQuiz, id(to), alex, ageAccess(band));

describe("ageAccess", () => {
  it("lets only 18+ pay or share ad data, and 16+ compare and keep answers", () => {
    const table = AgeBand.literals.map((band) => [band, ageAccess(band)] as const);
    expect(table.filter(([, a]) => a.pays).map(([band]) => band)).toEqual(["18+"]);
    expect(table.filter(([, a]) => a.adData).map(([band]) => band)).toEqual(["18+"]);
    expect(table.filter(([, a]) => a.compares).map(([band]) => band)).toEqual(["16-17", "18+"]);
    expect(table.filter(([, a]) => a.keepsAnswers).map(([band]) => band)).toEqual(["16-17", "18+"]);
    expect(table.filter(([, a]) => !a.continues).map(([band]) => band)).toEqual(["under-13"]);
  });

  it("labels every range by its numbers only", () => {
    expect(Object.values(ageBandLabels)).toEqual([
      "Under 13",
      "13 to 15",
      "16 to 17",
      "18 or older",
    ]);
  });
});

describe("landingStep", () => {
  it("shows an adult the paywall", () => {
    expect(land("18+", "paywall")).toBe("paywall");
  });

  it("takes 16 and 17 past the paywall to the partner", () => {
    expect(land("16-17", "result")).toBe("result");
    expect(land("16-17", "paywall")).toBe("invite");
  });

  it("takes 13 to 15 past the paywall and the partner, straight to the app", () => {
    expect(land("13-15", "result")).toBe("result");
    expect(land("13-15", "paywall")).toBe("get-the-app");
    expect(land("13-15", "invite")).toBe("get-the-app");
  });

  it("ends the run under 13", () => {
    expect(land("under-13", "result")).toBeUndefined();
  });
});
