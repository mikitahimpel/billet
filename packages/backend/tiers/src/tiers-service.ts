import { Clock, Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { PartnerPush } from "@billet/backend-modules/partner-push";
import { tierLibrary, type TierLibrary } from "@billet/contracts-tiers/tier-library";
import {
  furthestApart,
  guessCardsOf,
  guessesFit,
  guessResults,
  ownCardsFit,
  photosOf,
  rankingFits,
  sameRow,
} from "@billet/contracts-tiers/tier-rules";
import { packOf, themeOf, themePacks, tierThemes } from "@billet/contracts-tiers/tier-themes";
import type {
  DeleteOwnThemeRequest,
  GameTheme,
  NewGame,
  OwnTheme,
  PackEntry,
  SaveOwnThemeRequest,
  SaveTierListRequest,
  SaveTogetherRequest,
  StartTierGameRequest,
  TierGame,
  TierGameSummary,
  TiersHome,
  TiersPlus,
} from "@billet/contracts-tiers/tiers-api";
import { TiersAccess, type TiersPair } from "./tiers-access.ts";
import {
  TiersConflict,
  TiersInvalid,
  TiersNeedsPlus,
  TiersNotFound,
  type TiersUnavailable,
} from "./tiers-error.ts";
import { TierGameIds } from "./tiers-ids.ts";
import {
  type StoredOwnTheme,
  type StoredTierGame,
  type StoredTierList,
  TiersRepository,
} from "./tiers-repository.ts";

/** Who is asking: their account, their pair if any, and whether the pair has Plus. */
export interface TiersCaller {
  readonly userId: UserId;
  readonly pair: TiersPair | undefined;
  readonly plus: TiersPlus;
}

export type TiersFailure = TiersNotFound | TiersUnavailable;

/** The notification group of every tier lists push. */
export const tiersThread = "tier-lists";

const pushTitle = "Tier lists";

const packs: ReadonlyArray<PackEntry> = themePacks.map((pack) => ({
  id: pack.id,
  title: pack.title,
  access: pack.access,
  themes: tierThemes
    .filter((theme) => theme.pack === pack.id)
    .map((theme) => ({
      slug: theme.slug,
      title: theme.title,
      emoji: theme.emoji,
      cards: theme.cards.length,
    })),
}));

/** Tier lists for two (docs/tier-lists.md): one free game per pair, then Plus starts the next. */
export class TiersService extends Context.Service<
  TiersService,
  {
    /** The caller, or `TiersNotFound` while tier lists are closed to them. */
    readonly caller: (
      userId: UserId,
      appVersion: string,
    ) => Effect.Effect<TiersCaller, TiersFailure>;
    readonly home: (caller: TiersCaller) => Effect.Effect<TiersHome, TiersFailure>;
    readonly start: (
      caller: TiersCaller,
      request: StartTierGameRequest,
    ) => Effect.Effect<TierGame, TiersFailure | TiersConflict | TiersNeedsPlus>;
    readonly game: (caller: TiersCaller, id: string) => Effect.Effect<TierGame, TiersFailure>;
    readonly saveList: (
      caller: TiersCaller,
      request: SaveTierListRequest,
    ) => Effect.Effect<TierGame, TiersFailure | TiersConflict | TiersInvalid>;
    readonly drop: (
      caller: TiersCaller,
      id: string,
    ) => Effect.Effect<TiersHome, TiersFailure | TiersConflict>;
    /** The card library own themes are made from. */
    readonly library: TierLibrary;
    readonly saveTheme: (
      caller: TiersCaller,
      request: SaveOwnThemeRequest,
    ) => Effect.Effect<TiersHome, TiersFailure | TiersConflict | TiersInvalid | TiersNeedsPlus>;
    /** Deleting what the pair made never needs Plus. */
    readonly deleteTheme: (
      caller: TiersCaller,
      request: DeleteOwnThemeRequest,
    ) => Effect.Effect<TiersHome, TiersFailure | TiersConflict>;
    readonly saveTogether: (
      caller: TiersCaller,
      request: SaveTogetherRequest,
    ) => Effect.Effect<TierGame, TiersFailure | TiersConflict | TiersInvalid | TiersNeedsPlus>;
    /** Every game of these pairs goes: a pair ended, or a member deleted their account. */
    readonly forgetPairs: (pairs: ReadonlyArray<PairId>) => Effect.Effect<void, TiersUnavailable>;
  }
>()("@billet/backend-tiers/TiersService") {
  static readonly layer: Layer.Layer<
    TiersService,
    never,
    TiersRepository | TiersAccess | TierGameIds | PartnerPush
  > = Layer.effect(
    TiersService,
    Effect.gen(function* () {
      const repository = yield* TiersRepository;
      const access = yield* TiersAccess;
      const ids = yield* TierGameIds;
      const push = yield* PartnerPush;

      const caller = Effect.fn("TiersService.caller")(function* (
        userId: UserId,
        appVersion: string,
      ) {
        const pair = yield* access.pairOf(userId);
        const open = yield* access.open(pair?.pairId, appVersion);
        if (!open) return yield* new TiersNotFound();
        const plus = yield* access.plusFor(userId, pair, appVersion);
        return { userId, pair, plus };
      });

      const cardIdsOf = (game: StoredTierGame) => game.theme.cards.map(({ id }) => id);

      const sideOf = (userId: string, who: TiersCaller) =>
        userId === who.userId ? ("me" as const) : ("partner" as const);

      const view = (
        game: StoredTierGame,
        lists: ReadonlyArray<StoredTierList>,
        who: TiersCaller,
      ): TierGame => {
        const mine = lists.find((list) => list.gameId === game.id && list.userId === who.userId);
        const theirs = lists.find(
          (list) => list.gameId === game.id && list.userId === who.pair?.partnerId,
        );
        const cards = cardIdsOf(game);
        const open = game.openedAt !== null && mine !== undefined && theirs !== undefined;
        return {
          id: game.id,
          theme: game.theme,
          startedBy: sideOf(game.startedBy, who),
          startedAt: game.startedAt,
          openedAt: game.openedAt,
          state: game.openedAt === null ? "ranking" : "open",
          free: game.free,
          guessCards: game.guessCards,
          mine: mine === undefined ? null : { ranking: mine.ranking, guesses: mine.guesses },
          partner: theirs === undefined ? "none" : "ranked",
          result: open
            ? {
                partner: theirs.ranking,
                sameRow: sameRow(cards, mine.ranking, theirs.ranking),
                furthest: furthestApart(cards, mine.ranking, theirs.ranking),
                myGuesses: guessResults(mine.guesses, theirs.ranking),
                partnerGuesses: guessResults(theirs.guesses, mine.ranking),
              }
            : null,
          together:
            game.together === null
              ? null
              : {
                  ranking: game.together.ranking,
                  version: game.together.version,
                  movedBy: sideOf(game.together.movedBy, who),
                  movedAt: game.together.movedAt,
                },
        };
      };

      const ownView = (theme: StoredOwnTheme, who: TiersCaller): OwnTheme => ({
        id: theme.id,
        title: theme.title,
        emoji: theme.emoji,
        cards: theme.cards,
        madeBy: sideOf(theme.madeBy, who),
        madeAt: theme.madeAt,
        version: theme.version,
      });

      const themesOf = (who: TiersCaller) =>
        who.pair === undefined ? Effect.succeed([]) : repository.themesOf(who.pair.pairId);

      const summaryOf = (game: TierGame): TierGameSummary => ({
        id: game.id,
        title: game.theme.title,
        emoji: game.theme.emoji,
        openedAt: game.openedAt ?? game.startedAt,
        sameRow: game.result?.sameRow.length ?? 0,
        cards: game.theme.cards.length,
      });

      /** The pair's games with their lists, as the caller sees them. */
      const gamesOf = Effect.fn("TiersService.gamesOf")(function* (who: TiersCaller) {
        if (who.pair === undefined) return { stored: [], games: [] };
        const stored = yield* repository.gamesOf(who.pair.pairId);
        const lists = yield* repository.listsOf(stored.map(({ id }) => id));
        return { stored, games: stored.map((game) => view(game, lists, who)) };
      });

      const newGameOf = (who: TiersCaller, stored: ReadonlyArray<StoredTierGame>): NewGame => {
        if (who.pair === undefined) return "unpaired";
        if (stored.some((game) => game.openedAt === null)) return "busy";
        if (who.plus === "active") return "plus";
        // Where Plus can't be bought there is nothing to unlock, so the one-free-game limit
        // would only be a wall: every game stays free, on the starter themes.
        if (who.plus === "closed") return "free";
        return stored.some((game) => game.free) ? "locked" : "free";
      };

      const home = Effect.fn("TiersService.home")(function* (who: TiersCaller) {
        const { stored, games } = yield* gamesOf(who);
        const past = games
          .filter((game) => game.state === "open")
          .map(summaryOf)
          .toSorted((a, b) => b.openedAt - a.openedAt);
        const own = yield* themesOf(who);
        const result: TiersHome = {
          packs,
          own: own.map((theme) => ownView(theme, who)),
          current: games.find((game) => game.state === "ranking") ?? null,
          past,
          paired: who.pair !== undefined,
          plus: who.plus,
          newGame: newGameOf(who, stored),
        };
        return result;
      });

      const findGame = Effect.fn("TiersService.findGame")(function* (who: TiersCaller, id: string) {
        const { stored, games } = yield* gamesOf(who);
        const position = stored.findIndex((game) => game.id === id);
        const storedGame = stored[position];
        const game = games[position];
        if (storedGame === undefined || game === undefined) return yield* new TiersNotFound();
        return { stored: storedGame, game };
      });

      /** A ready theme by slug, or one of the pair's own by id; only the starter pack is free. */
      const gameThemeOf = Effect.fn("TiersService.gameThemeOf")(function* (
        who: TiersCaller,
        ref: string,
      ) {
        const ready = themeOf(ref);
        if (ready !== undefined) {
          const game: GameTheme = {
            ref: ready.slug,
            title: ready.title,
            emoji: ready.emoji,
            cards: ready.cards,
          };
          return { game, starter: packOf(ready.pack)?.access === "starter" };
        }
        const own = (yield* themesOf(who)).find((theme) => theme.id === ref);
        if (own === undefined) return undefined;
        const game: GameTheme = {
          ref: own.id,
          title: own.title,
          emoji: own.emoji,
          cards: own.cards,
        };
        return { game, starter: false };
      });

      const start = Effect.fn("TiersService.start")(function* (
        who: TiersCaller,
        request: StartTierGameRequest,
      ) {
        const pair = who.pair;
        if (pair === undefined) return yield* new TiersConflict({ reason: "unpaired" });
        const theme = yield* gameThemeOf(who, request.theme);
        if (theme === undefined) return yield* new TiersNotFound();
        const { stored } = yield* gamesOf(who);
        const newGame = newGameOf(who, stored);
        if (newGame === "busy") return yield* new TiersConflict({ reason: "busy" });
        if (newGame === "locked") return yield* new TiersNeedsPlus();
        if (newGame === "free" && !theme.starter) return yield* new TiersNeedsPlus();
        const id = yield* ids.next;
        const cards = theme.game.cards.map((card) => card.id);
        const game: StoredTierGame = {
          id,
          pairId: pair.pairId,
          theme: theme.game,
          startedBy: who.userId,
          startedAt: yield* Clock.currentTimeMillis,
          openedAt: null,
          free: newGame === "free",
          guessCards: guessCardsOf(id, cards),
          together: null,
        };
        yield* repository.insertGame(game);
        yield* push.alert(pair.partnerId, {
          thread: tiersThread,
          title: pushTitle,
          body: `Your partner started a tier list: ${theme.game.title}. Your turn, whenever you like.`,
          collapseId: `tiers-${id}`,
        });
        return view(game, [], who);
      });

      const saveList = Effect.fn("TiersService.saveList")(function* (
        who: TiersCaller,
        request: SaveTierListRequest,
      ) {
        const { stored: game, game: current } = yield* findGame(who, request.game);
        if (current.state === "open") return yield* new TiersConflict({ reason: "open" });
        if (!rankingFits(request.ranking, cardIdsOf(game))) return yield* new TiersInvalid();
        if (!guessesFit(request.guesses, game.guessCards)) return yield* new TiersInvalid();
        const now = yield* Clock.currentTimeMillis;
        yield* repository.saveList({
          gameId: game.id,
          userId: who.userId,
          ranking: request.ranking,
          guesses: request.guesses,
          rankedAt: now,
        });
        const partnerId = who.pair?.partnerId;
        if (current.partner === "ranked" && partnerId !== undefined) {
          yield* repository.open(game.id, now);
          yield* push.alert(partnerId, {
            thread: tiersThread,
            title: pushTitle,
            body: `Both lists are in: ${game.theme.title}. See them side by side.`,
            collapseId: `tiers-${game.id}`,
          });
        }
        return (yield* findGame(who, request.game)).game;
      });

      const drop = Effect.fn("TiersService.drop")(function* (who: TiersCaller, id: string) {
        const { game } = yield* findGame(who, id);
        if (game.state === "open") return yield* new TiersConflict({ reason: "open" });
        if (game.startedBy !== "me") return yield* new TiersConflict({ reason: "not-yours" });
        yield* repository.removeGame(game.id);
        return yield* home(who);
      });

      const saveTheme = Effect.fn("TiersService.saveTheme")(function* (
        who: TiersCaller,
        request: SaveOwnThemeRequest,
      ) {
        const pair = who.pair;
        if (pair === undefined) return yield* new TiersConflict({ reason: "unpaired" });
        if (who.plus !== "active") return yield* new TiersNeedsPlus();
        if (!ownCardsFit(request.cards)) return yield* new TiersInvalid();
        for (const photo of photosOf(request.cards)) {
          const owned = yield* access.ownsMedia(pair.pairId, photo);
          if (!owned) return yield* new TiersInvalid();
        }
        const kept = yield* repository.themesOf(pair.pairId);
        const previous = kept.find((theme) => theme.id === request.id);
        if (request.id !== null && previous === undefined) return yield* new TiersNotFound();
        const now = yield* Clock.currentTimeMillis;
        const id = previous?.id ?? `own-${yield* ids.next}`;
        yield* repository.saveTheme({
          id,
          pairId: pair.pairId,
          title: request.title,
          emoji: request.emoji,
          cards: request.cards,
          madeBy: previous?.madeBy ?? who.userId,
          madeAt: previous?.madeAt ?? now,
          version: (previous?.version ?? 0) + 1,
        });
        return yield* home(who);
      });

      const deleteTheme = Effect.fn("TiersService.deleteTheme")(function* (
        who: TiersCaller,
        request: DeleteOwnThemeRequest,
      ) {
        const pair = who.pair;
        if (pair === undefined) return yield* new TiersConflict({ reason: "unpaired" });
        const kept = yield* repository.themesOf(pair.pairId);
        if (!kept.some((theme) => theme.id === request.theme)) return yield* new TiersNotFound();
        yield* repository.removeTheme(pair.pairId, request.theme);
        return yield* home(who);
      });

      const saveTogether = Effect.fn("TiersService.saveTogether")(function* (
        who: TiersCaller,
        request: SaveTogetherRequest,
      ) {
        const { stored: game, game: current } = yield* findGame(who, request.game);
        if (current.state !== "open") return yield* new TiersConflict({ reason: "not-open" });
        if (who.plus !== "active") return yield* new TiersNeedsPlus();
        if (!rankingFits(request.ranking, cardIdsOf(game))) return yield* new TiersInvalid();
        const saved = yield* repository.saveTogether(game.id, request.version, {
          ranking: request.ranking,
          version: request.version + 1,
          movedBy: who.userId,
          movedAt: yield* Clock.currentTimeMillis,
        });
        if (!saved) return yield* new TiersConflict({ reason: "stale" });
        return (yield* findGame(who, request.game)).game;
      });

      return TiersService.of({
        caller,
        home,
        start,
        game: (who, id) => Effect.map(findGame(who, id), ({ game }) => game),
        saveList,
        drop,
        library: tierLibrary,
        saveTheme,
        deleteTheme,
        saveTogether,
        forgetPairs: repository.forgetPairs,
      });
    }),
  );
}
