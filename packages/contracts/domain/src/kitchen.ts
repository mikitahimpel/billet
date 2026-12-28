import { Schema } from "effect";

/** A kitchen appliance the shop sells. Never reused. */
export const ApplianceId = Schema.Literals(["stove", "blender", "mixer", "oven"]);
export type ApplianceId = typeof ApplianceId.Type;

export interface Appliance {
  readonly id: ApplianceId;
  /** In coins. */
  readonly price: number;
}

/** In coins. All four are about seven weeks of full play; see docs/kitchen-cooking.md. */
export const appliancePrices: Readonly<Record<ApplianceId, number>> = {
  stove: 90,
  blender: 120,
  mixer: 160,
  oven: 240,
};

/** Canonical: one partner's unlock is both partners', and it is kept for good. */
export const appliances: ReadonlyArray<Appliance> = ApplianceId.literals.map((id) => ({
  id,
  price: appliancePrices[id],
}));

export const applianceOf = (id: string): Appliance | undefined =>
  appliances.find((entry) => entry.id === id);
