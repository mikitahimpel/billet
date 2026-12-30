import { Clock, Context, Effect, Layer, Schema, Semaphore } from "effect";
import { EpochMillis, type UserId } from "@billet/contracts-domain/ids";
import type { PairGameKind } from "@billet/contracts-domain/pair-game";
import {
  ApplianceId,
  plusAppliances,
  plusRecipes,
  recipeIds,
  type RecipeId,
} from "@billet/contracts-domain/kitchen";
import {
  PlayGame,
  type ApplianceAccess,
  type KitchenAccess,
  type PlayAccess,
  type PlayKitchen,
  type PlayPlus,
} from "@billet/contracts-http-api/play";
import { RoomStore } from "./room-store.ts";

/**
 * What a start of a Plus game may do, as the service decides it for the caller
 * (docs/games-in-room.md#server). `plus`: the pair has Plus. `open`: nothing is locked for this
 * caller (Plus closed, the place off, or an app below 1.2). `metered`: Plus is offered and the
 * pair has none, so only the free game goes.
 */
export const PlayPass = Schema.Literals(["plus", "open", "metered"]);
export type PlayPass = typeof PlayPass.Type;

/** A round id, an episode or a journal entry id: what names one game of `game`. */
export const PlayRef = Schema.String.check(
  Schema.isPattern(/^[A-Za-z0-9][A-Za-z0-9-]*$/),
  Schema.isMaxLength(64),
);
export type PlayRef = typeof PlayRef.Type;

/** The pair's free game of `game`: one row per game at most. */
export const PlayFreeRow = Schema.Struct({ game: PlayGame, ref: PlayRef, at: EpochMillis });
export type PlayFreeRow = typeof PlayFreeRow.Type;

/** A start goes, and becomes the free game when `write` is set, or it needs Plus. */
export type PlayClaim =
  | { readonly _tag: "Go"; readonly write?: PlayFreeRow }
  | { readonly _tag: "NeedsPlus" };

/**
 * Pure. A start under Plus never uses the free game, so a pair whose Plus ends still has it. The
 * same start again (a retry) always goes. A start that is not under Plus with the free game unused
 * becomes the free one, so a game played while Plus was closed counts once Plus is offered.
 */
export const decidePlayClaim = (
  free: PlayFreeRow | undefined,
  game: PlayGame,
  ref: PlayRef,
  pass: PlayPass,
  at: EpochMillis,
): PlayClaim => {
  if (pass === "plus") return { _tag: "Go" };
  if (free === undefined) return { _tag: "Go", write: { game, ref, at } };
  if (free.ref === ref || pass === "open") return { _tag: "Go" };
  return { _tag: "NeedsPlus" };
};

/** The access of a game for a pair whose Plus is `plus` and whose free game of it is `used`. */
export const playAccessOf = (plus: PlayPlus, used: boolean): PlayAccess => {
  switch (plus) {
    case "active":
      return "plus";
    case "closed":
      return "free";
    case "offered":
      return used ? "locked" : "freeGameLeft";
  }
};

/** A kitchen recipe's access; `listed`: it is part of Plus. */
export const kitchenAccessOf = (plus: PlayPlus, listed: boolean): KitchenAccess => {
  if (!listed) return "free";
  switch (plus) {
    case "active":
      return "plus";
    case "closed":
      return "free";
    case "offered":
      return "locked";
  }
};

/** Which recipes and appliances are part of Plus: the contract's lists, or a test's. */
export interface KitchenPlusLists {
  readonly recipes: ReadonlyArray<RecipeId>;
  readonly appliances: ReadonlyArray<ApplianceId>;
}

export const kitchenPlusLists: KitchenPlusLists = {
  recipes: plusRecipes,
  appliances: plusAppliances,
};

/**
 * An appliance's access: bought is the pair's for good; else Plus brings a listed one; else it is
 * for sale. Plus `closed` brings nothing, as there is no Plus to have.
 */
export const applianceAccessOf = (
  plus: PlayPlus,
  owned: boolean,
  listed: boolean,
): ApplianceAccess => {
  if (owned) return "owned";
  return plus === "active" && listed ? "plus" : "buyable";
};

/**
 * Every recipe, then every appliance, with its access for a pair whose Plus is `plus` and which
 * bought `owned`.
 */
export const playKitchenOf = (
  plus: PlayPlus,
  owned: ReadonlyArray<ApplianceId>,
  lists: KitchenPlusLists = kitchenPlusLists,
): PlayKitchen => ({
  recipes: recipeIds.map((recipe) => ({
    recipe,
    access: kitchenAccessOf(plus, lists.recipes.includes(recipe)),
  })),
  appliances: ApplianceId.literals.map((appliance) => ({
    appliance,
    access: applianceAccessOf(
      plus,
      owned.includes(appliance),
      lists.appliances.includes(appliance),
    ),
  })),
});

/** The Plus game a pair game is, if it is one. The kitchen stays free. */
export const playGameOfPairGame = (kind: PairGameKind): PlayGame | undefined => {
  switch (kind) {
    case "sudoku":
    case "shelf":
    case "keys":
    case "checkers":
      return kind;
    case "kitchen":
      return undefined;
  }
};

/** The free games of one room. Failures are defects, as for `RoomStore`. */
export class PlayFreeStore extends Context.Service<
  PlayFreeStore,
  {
    readonly all: Effect.Effect<ReadonlyArray<PlayFreeRow>>;
    /** Stores `row` unless its game already has one. */
    readonly put: (row: PlayFreeRow) => Effect.Effect<void>;
    /** Deletes every row: the pair is ending. */
    readonly forget: Effect.Effect<void>;
  }
>()("@billet/backend-pair-room/PlayFreeStore") {}

/** Claims the free game of `game` for a start, through `store`. Callers hold their own lock. */
export const claimPlay = (
  store: PlayFreeStore["Service"],
  game: PlayGame,
  ref: PlayRef,
  pass: PlayPass,
): Effect.Effect<PlayClaim> =>
  Effect.gen(function* () {
    const rows = yield* store.all;
    const free = rows.find((row) => row.game === game);
    const claim = decidePlayClaim(free, game, ref, pass, yield* Clock.currentTimeMillis);
    if (claim._tag === "Go" && claim.write !== undefined) yield* store.put(claim.write);
    return claim;
  });

export const PlayCommand = Schema.TaggedUnion({
  View: {},
  Claim: { game: PlayGame, ref: PlayRef, pass: PlayPass },
});
export type PlayCommand = typeof PlayCommand.Type;

/** The games whose free one is used, that a claim went, or that the room is not open or needs Plus. */
export const PlayResult = Schema.TaggedUnion({
  Used: { games: Schema.Array(PlayGame) },
  Claimed: {},
  Refused: { reason: Schema.Literals(["NotOpen", "NeedsPlus"]) },
});
export type PlayResult = typeof PlayResult.Type;

/**
 * The free games of one room, for a game whose start is not a room command of its own: a hide in
 * Hide & seek is a cat journal entry. Pair games and the story claim inside their own rooms.
 */
export class PlayRoom extends Context.Service<PlayRoom>()("@billet/backend-pair-room/PlayRoom", {
  make: Effect.gen(function* () {
    const store = yield* PlayFreeStore;
    const room = yield* RoomStore;
    const lock = yield* Semaphore.make(1);

    const run = (by: UserId, command: PlayCommand): Effect.Effect<PlayResult> =>
      Effect.gen(function* () {
        const state = yield* room.load;
        if (state._tag !== "Active" || !state.members.some((member) => member.user === by)) {
          return PlayResult.cases.Refused.make({ reason: "NotOpen" });
        }
        if (command._tag === "View") {
          const rows = yield* store.all;
          return PlayResult.cases.Used.make({ games: rows.map((row) => row.game) });
        }
        const claim = yield* claimPlay(store, command.game, command.ref, command.pass);
        return claim._tag === "Go"
          ? PlayResult.cases.Claimed.make({})
          : PlayResult.cases.Refused.make({ reason: "NeedsPlus" });
      }).pipe(lock.withPermits(1));

    return { run, forget: store.forget.pipe(lock.withPermits(1)) };
  }),
}) {
  static readonly layer = Layer.effect(PlayRoom, PlayRoom.make);
}
