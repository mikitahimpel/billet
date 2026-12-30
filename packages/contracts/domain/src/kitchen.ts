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

/** The number of recipes in the book (docs/kitchen-cooking.md, "Recipes"). */
export const recipeCount = 10;

/** A recipe's fixed id, as a dish carries it in the move. Never renumbered. */
export const RecipeId = Schema.Int.check(
  Schema.isBetween({ minimum: 0, maximum: recipeCount - 1 }),
);
export type RecipeId = typeof RecipeId.Type;

/** Every recipe id, in book order. */
export const recipeIds: ReadonlyArray<RecipeId> = Array.from(
  { length: recipeCount },
  (_, id) => id,
);

/**
 * The recipes that are part of Ourio Plus. Empty: which ones is the owner's call, and until it is
 * made every recipe is free. A recipe not listed is free for every pair.
 */
export const plusRecipes: ReadonlyArray<RecipeId> = [];

/**
 * The appliances that are part of Ourio Plus: a pair without Plus can't buy one where Plus is
 * offered. Empty until the owner decides; one bought before it was listed stays the pair's.
 */
export const plusAppliances: ReadonlyArray<ApplianceId> = [];
