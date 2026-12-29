import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { PlayPlus } from "@billet/contracts-http-api/play";
import type { PlayPass } from "@billet/backend-pair-room/play";
import type { NotesUnavailable } from "./notes-error.ts";

/**
 * What the chest's Plus games need from outside the room (docs/games-in-room.md#server). The
 * platform answers it: `open` from the `play-place` flag for the pair and the caller's build (1.2
 * or later; the dev stage ignores the flag, never the build), `plusFor` from the Plus gate and the
 * pair's subscription. Tests use `PlayAccess.fixed`.
 */
export class PlayAccess extends Context.Service<
  PlayAccess,
  {
    readonly open: (pairId: PairId, appVersion: string) => Effect.Effect<boolean, NotesUnavailable>;
    readonly plusFor: (
      userId: UserId,
      pairId: PairId,
      appVersion: string,
    ) => Effect.Effect<PlayPlus, NotesUnavailable>;
  }
>()("@billet/backend-notes/PlayAccess") {
  static readonly fixed = (options: { readonly open: boolean; readonly plus: PlayPlus }) =>
    Layer.succeed(PlayAccess, {
      open: () => Effect.succeed(options.open),
      plusFor: () => Effect.succeed(options.plus),
    });
}

/** Pure. Where the place is off for the caller, or Plus can't be bought, nothing is metered. */
export const playPassOf = (open: boolean, plus: PlayPlus): PlayPass => {
  if (!open) return "open";
  switch (plus) {
    case "active":
      return "plus";
    case "closed":
      return "open";
    case "offered":
      return "metered";
  }
};

/** The pass a start by `userId` carries into the room. Plus is asked only where the place is on. */
export const playPassFor = (
  access: PlayAccess["Service"],
  userId: UserId,
  pairId: PairId,
  appVersion: string,
): Effect.Effect<PlayPass, NotesUnavailable> =>
  Effect.gen(function* () {
    const open = yield* access.open(pairId, appVersion);
    if (!open) return playPassOf(false, "closed");
    return playPassOf(true, yield* access.plusFor(userId, pairId, appVersion));
  }).pipe(Effect.withSpan("PlayAccess.passFor"));
