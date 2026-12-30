import { Schema } from "effect";
import { ApplianceId, RecipeId } from "@billet/contracts-domain/kitchen";

/**
 * The games in the chest that are part of Ourio Plus (docs/games-in-room.md#ourio-plus). A pair
 * without Plus plays one whole game of each for free. A phone ignores a game it does not know.
 */
export const PlayGame = Schema.Literals([
  "sudoku",
  "shelf",
  "keys",
  "checkers",
  "mischief",
  "story",
]);
export type PlayGame = typeof PlayGame.Type;

/**
 * `free`: Plus can't be bought by the caller, so nothing is locked and no Plus word shows.
 * `freeGameLeft`: the pair's free game of this one is not used. `plus`: the pair has Plus.
 * `locked`: the free game is used; a new one needs Plus. A game going on always goes on.
 */
export const PlayAccess = Schema.Literals(["free", "freeGameLeft", "plus", "locked"]);
export type PlayAccess = typeof PlayAccess.Type;

/** As the quiz and tier lists: the pair has Plus, may buy it, or can't see it at all. */
export const PlayPlus = Schema.Literals(["active", "offered", "closed"]);
export type PlayPlus = typeof PlayPlus.Type;

export const PlayGameAccess = Schema.Struct({ game: PlayGame, access: PlayAccess });
export type PlayGameAccess = typeof PlayGameAccess.Type;

/**
 * A kitchen recipe's or appliance's access (docs/kitchen-cooking.md). `free`: anyone cooks or buys
 * it, as every item not in `plusRecipes` or `plusAppliances`, and every item where Plus is closed.
 * `plus`: a Plus item, and the pair has Plus. `locked`: a Plus item, Plus is offered, the pair has
 * none. There is no free first one, as for the games.
 */
export const KitchenAccess = Schema.Literals(["free", "plus", "locked"]);
export type KitchenAccess = typeof KitchenAccess.Type;

export const PlayRecipeAccess = Schema.Struct({ recipe: RecipeId, access: KitchenAccess });
export type PlayRecipeAccess = typeof PlayRecipeAccess.Type;

export const PlayApplianceAccess = Schema.Struct({ appliance: ApplianceId, access: KitchenAccess });
export type PlayApplianceAccess = typeof PlayApplianceAccess.Type;

/** Every recipe by id, then every appliance, each with its access. */
export const PlayKitchen = Schema.Struct({
  recipes: Schema.Array(PlayRecipeAccess),
  appliances: Schema.Array(PlayApplianceAccess),
});
export type PlayKitchen = typeof PlayKitchen.Type;

/**
 * `GET /v1/play`: every Plus game of the chest with its access, in the order of `PlayGame`, and
 * the kitchen's. `kitchen` is absent from a server before it, which a phone reads as all free.
 */
export const PlayResponse = Schema.Struct({
  plus: PlayPlus,
  games: Schema.Array(PlayGameAccess),
  kitchen: Schema.optionalKey(PlayKitchen),
});
export type PlayResponse = typeof PlayResponse.Type;
