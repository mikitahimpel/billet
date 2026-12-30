import { describe, expect, it, vi } from "vitest";
import type { EpochMillis } from "@billet/contracts-domain/ids";
import { decide } from "../src/decide.ts";
import type { PlayPass } from "../src/play.ts";
import { RoomCommand } from "../src/room-command.ts";
import type { ActiveRoom } from "../src/room-state.ts";
import { active, alice, uuid } from "./samples.ts";

// The contract lists no Plus appliance yet; the oven stands in for the one the owner will list.
vi.mock("@billet/contracts-domain/kitchen", async (original) => ({
  ...(await original<typeof import("@billet/contracts-domain/kitchen")>()),
  plusAppliances: ["oven"],
}));

const monday: EpochMillis = Date.UTC(2024, 0, 8, 12);
const rich: ActiveRoom = { ...active, wallet: { ...active.wallet, balance: 2000 } };

const order = (appliance: "oven" | "stove", pass?: PlayPass) =>
  RoomCommand.cases.Order.make({
    id: uuid(1),
    by: alice,
    offer: { _tag: "Appliance", appliance },
    at: monday,
    ...(pass === undefined ? {} : { pass }),
  });

describe("ordering a Plus appliance", () => {
  it("refuses it to a pair offered Plus without it, charging nothing", () => {
    const decision = decide(rich, order("oven", "metered"));
    expect(decision).toMatchObject({ _tag: "Rejected", rejection: { _tag: "NeedsPlus" } });
  });

  it("sells it under Plus, where Plus is closed, and to a caller with no pass", () => {
    for (const pass of ["plus", "open", undefined] as const) {
      const decision = decide(rich, order("oven", pass));
      expect(decision._tag, `pass ${pass}`).toBe("Accepted");
    }
  });

  it("sells an appliance that is not part of Plus to a metered pair", () => {
    expect(decide(rich, order("stove", "metered"))._tag).toBe("Accepted");
  });

  it("answers a pair that owns it already as owned, before Plus", () => {
    const owned: ActiveRoom = { ...rich, appliances: ["oven"] };
    expect(decide(owned, order("oven", "metered"))).toMatchObject({
      rejection: { _tag: "OfferOwned", offer: "oven" },
    });
  });
});
