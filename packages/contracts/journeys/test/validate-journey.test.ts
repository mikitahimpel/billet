import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import firstGame from "../journeys/first-game.json" with { type: "json" };
import invitePartner from "../journeys/invite-partner.json" with { type: "json" };
import { journeyTexts } from "../src/journey-catalog.ts";
import { Journey } from "../src/journey.ts";
import { validateJourney } from "../src/validate-journey.ts";

type Json = Record<string, any>;

/** A shipped journey with one change, as JSON, so a test reads as the edit a person would make. */
const edited = (source: unknown, edit: (journey: Json) => void) => {
  const journey = structuredClone(source) as Json;
  edit(journey);
  return validateJourney(Schema.decodeUnknownSync(Journey)(journey), journeyTexts).map(
    ({ rule }) => rule,
  );
};

describe("validateJourney", () => {
  it("refuses a key the events don't carry yet", () => {
    expect(edited(firstGame, (j) => (j.key = "invite"))).toContain("key-unavailable");
  });

  it("refuses a window over 90 days", () => {
    expect(edited(firstGame, (j) => (j.window = "91d"))).toContain("window");
  });

  it("refuses one step, a repeated step id and a separate first step", () => {
    expect(edited(firstGame, (j) => (j.steps = [j.steps[0]]))).toContain("step-count");
    expect(edited(firstGame, (j) => (j.steps[1].id = "onboarding"))).toContain("step-id");
    expect(edited(firstGame, (j) => (j.steps[0].link = "separate"))).toContain("first-separate");
  });

  it("allows by pair only on the account key", () => {
    expect(edited(firstGame, (j) => (j.key = "pair"))).toContain("by-pair");
  });

  it("refuses a field the events don't have yet", () => {
    expect(
      edited(firstGame, (j) => (j.steps[0].where = [{ field: "utm_source", is: "x" }])),
    ).toContain("field-unavailable");
    expect(edited(firstGame, (j) => j.breakdowns.push("referrer"))).toContain("field-unavailable");
  });

  it("refuses a survey on a step that isn't there, or a drop-off the wrong way round", () => {
    expect(edited(firstGame, (j) => (j.surveys[0].at.step = "nowhere"))).toContain("survey-step");
    expect(
      edited(invitePartner, (j) => {
        j.surveys[0].at.dropOff.after = "paired";
        j.surveys[0].at.dropOff.before = "onboarded";
      }),
    ).toContain("survey-drop-off");
  });

  it("refuses a way on to no question, a loop and an option that isn't there", () => {
    expect(
      edited(firstGame, (j) => (j.surveys[0].questions[0].next[0].goto = "nowhere")),
    ).toContain("next-question");
    expect(
      edited(
        firstGame,
        (j) => (j.surveys[0].questions[1].next = [{ when: { atLeast: 0 }, goto: "score" }]),
      ),
    ).toEqual(expect.arrayContaining(["survey-cycle", "next-score"]));
    expect(
      edited(invitePartner, (j) => (j.surveys[0].questions[0].next[0].when.option = "nope")),
    ).toContain("next-option");
  });

  it("refuses a question without its text in a language it is shown in", () => {
    expect(
      edited(firstGame, (j) => (j.surveys[0].questions[0].text = "first-game.nps.missing")),
    ).toContain("text-missing");
  });

  it("refuses a choice with one option and a scale of one point", () => {
    expect(
      edited(invitePartner, (j) => {
        j.surveys[0].questions[0].kind.options = ["other"];
        j.surveys[0].questions[0].next = [];
      }),
    ).toContain("options");
    expect(
      edited(firstGame, (j) => {
        j.surveys[0].questions[0].kind = { _tag: "Scale", min: 3, max: 3 };
      }),
    ).toContain("scale-range");
  });
});
