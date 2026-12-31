import { journeyById } from "@billet/contracts-journeys/journey-catalog";
import type { JourneyGroup } from "@billet/contracts-admin-api/journeys";
import { describe, expect, it } from "vitest";
import {
  defaultDraft,
  draftOf,
  enteredText,
  fileOf,
  stepRows,
  surveysByStep,
  withNextStep,
  withoutStep,
  withStep,
} from "../src/journeys/journey-view.ts";

const firstGame = journeyById("first-game");
const invitePartner = journeyById("invite-partner");

const step = (id: string, label: string, count: number | null, linked = true) => ({
  id,
  label,
  linked,
  count,
  fromPrevious: count === null ? null : { share: 0.5, low: 0.3, high: 0.7 },
  fromFirst: count === null ? null : 0.5,
  ratioToPrevious: linked ? null : 0.4,
  medianFromPrevious: count === null ? null : 3_600_000,
  medianFromFirst: count === null ? null : 7_200_000,
});

describe("the draft in the URL", () => {
  it("is the default without one, and refuses what is not a journey", () => {
    expect(draftOf(undefined)._tag).toBe("Ok");
    expect(draftOf("{")).toEqual({ _tag: "Bad", message: "The draft in the address is not JSON." });
    expect(draftOf(JSON.stringify({ ...defaultDraft, window: "forever" }))._tag).toBe("Bad");
  });

  it("changes, adds and removes steps, numbering their ids again", () => {
    const changed = withStep(defaultDraft, 1, "WidgetAdded");
    expect(changed.steps.map(({ events }) => events[0])).toEqual(["PairClaimed", "WidgetAdded"]);
    const added = withNextStep(changed, ["PairClaimed", "NoteSent"]);
    expect(added.steps.map(({ id }) => id)).toEqual(["step-1", "step-2", "step-3"]);
    expect(withoutStep(added, 0).steps.map(({ events }) => events[0])).toEqual([
      "WidgetAdded",
      "NoteSent",
    ]);
    expect(withoutStep(defaultDraft, 0)).toBe(defaultDraft);
  });

  it("prints the file to add", () => {
    expect(JSON.parse(fileOf(defaultDraft))).toEqual(defaultDraft);
  });
});

describe("a journey's rows", () => {
  it("puts each survey on its step, and a drop-off survey on the step it leaves", () => {
    expect(surveysByStep(firstGame!).get("first-game")?.[0]).toContain("2h after this step");
    expect(surveysByStep(invitePartner!).get("onboarded")?.[0]).toContain(
      'no "Pair formed" within 48h',
    );
  });

  it("shows too few, and a separate step as counted apart", () => {
    const group: JourneyGroup = {
      value: null,
      entered: 10,
      stillOpen: 2,
      steps: [
        step("onboarding", "Saw onboarding", 10),
        step("paired", "Pair formed", null),
        step("first-game", "First game", 4, false),
      ],
    };
    const rows = stepRows(firstGame!, group);
    expect(rows.map(({ count }) => count)).toEqual(["10", "too few", "4"]);
    expect(rows[2]).toMatchObject({ linked: false, bar: null, median: "—" });
    expect(rows[2]?.conversion).toContain("as many");
    expect(enteredText(firstGame!, group)).toBe("10 people did step 1; 2 still inside the window");
  });
});
