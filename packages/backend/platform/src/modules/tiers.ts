import { and, eq, inArray, isNull } from "drizzle-orm";
import { Effect, Layer, Option, Schema } from "effect";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { spanMethods } from "@billet/backend-observability/span-methods";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PaymentsConfig } from "@billet/backend-payments/payments-config";
import { PlusGate } from "@billet/backend-payments/plus-gate";
import { PlusService } from "@billet/backend-payments/plus-service";
import { TiersAccess } from "@billet/backend-tiers/tiers-access";
import { TiersUnavailable } from "@billet/backend-tiers/tiers-error";
import { tierListsFlag, tierListsKey } from "@billet/backend-tiers/tiers-flag";
import { TierGameIds } from "@billet/backend-tiers/tiers-ids";
import {
  type StoredTierGame,
  type StoredTierList,
  TiersRepository,
} from "@billet/backend-tiers/tiers-repository";
import { TiersRoutes } from "@billet/backend-tiers/tiers-routes";
import { TiersService } from "@billet/backend-tiers/tiers-service";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { CardId, Guesses, Ranking } from "@billet/contracts-tiers/tier-card";
import { GameTheme, TierGameId } from "@billet/contracts-tiers/tiers-api";
import { type DirectoryDatabase, openDirectoryDatabase } from "../directory-database.ts";
import type { PlatformModule } from "../feature-modules.ts";
import type { WorkerEnv } from "../worker-env.ts";
import { tierGames, tierLists } from "./tiers-schema.ts";

/** A test fails if the table's columns differ. */
export const TierGameRow = Schema.Struct({
  id: Schema.String,
  pairId: Schema.String,
  theme: Schema.String,
  startedBy: Schema.String,
  startedAt: Schema.Int,
  openedAt: Schema.NullOr(Schema.Int),
  free: Schema.Int,
  guessCards: Schema.String,
});

export const TierListRow = Schema.Struct({
  gameId: Schema.String,
  userId: Schema.String,
  ranking: Schema.String,
  guesses: Schema.String,
  rankedAt: Schema.Int,
});

const StoredGame = Schema.Struct({
  id: TierGameId,
  pairId: PairId,
  theme: Schema.fromJsonString(GameTheme),
  startedBy: UserId,
  startedAt: EpochMillis,
  openedAt: Schema.NullOr(EpochMillis),
  free: Schema.Int,
  guessCards: Schema.fromJsonString(Schema.Array(CardId)),
});

const StoredList = Schema.Struct({
  gameId: TierGameId,
  userId: UserId,
  ranking: Schema.fromJsonString(Ranking),
  guesses: Schema.fromJsonString(Guesses),
  rankedAt: EpochMillis,
});

const decodeGames = Schema.decodeUnknownEffect(Schema.Array(StoredGame));
const decodeLists = Schema.decodeUnknownEffect(Schema.Array(StoredList));
const encodeTheme = Schema.encodeSync(Schema.fromJsonString(GameTheme));
const encodeCards = Schema.encodeSync(Schema.fromJsonString(Schema.Array(CardId)));
const encodeRanking = Schema.encodeSync(Schema.fromJsonString(Ranking));
const encodeGuesses = Schema.encodeSync(Schema.fromJsonString(Guesses));

// A storage error can quote bound values, the lists among them, so nothing survives this.
const guarded = <A, E>(effect: Effect.Effect<A, E>) =>
  Effect.mapError(
    effect,
    (cause) => new TiersUnavailable({ reason: "directory-unavailable", cause }),
  );

const unreadable = (cause: unknown) => new TiersUnavailable({ reason: "row-unreadable", cause });

const makeTiersRepository = (db: DirectoryDatabase): TiersRepository["Service"] =>
  TiersRepository.of(
    spanMethods("TiersRepository", {
      gamesOf: (pairId) =>
        guarded(
          db
            .select()
            .from(tierGames)
            .where(eq(tierGames.pairId, pairId))
            .orderBy(tierGames.startedAt),
        ).pipe(
          Effect.flatMap((rows) => Effect.mapError(decodeGames(rows), unreadable)),
          Effect.map((rows) =>
            rows.map((row): StoredTierGame => ({ ...row, free: row.free === 1 })),
          ),
        ),
      listsOf: (games) =>
        games.length === 0
          ? Effect.succeed([])
          : guarded(
              db
                .select()
                .from(tierLists)
                .where(inArray(tierLists.gameId, [...games])),
            ).pipe(
              Effect.flatMap((rows) => Effect.mapError(decodeLists(rows), unreadable)),
              Effect.map((rows): ReadonlyArray<StoredTierList> => rows),
            ),
      insertGame: (game) =>
        guarded(
          db.insert(tierGames).values({
            id: game.id,
            pairId: game.pairId,
            theme: encodeTheme(game.theme),
            startedBy: game.startedBy,
            startedAt: game.startedAt,
            openedAt: game.openedAt,
            free: game.free ? 1 : 0,
            guessCards: encodeCards(game.guessCards),
          }),
        ).pipe(Effect.asVoid),
      saveList: (list) => {
        const values = {
          gameId: list.gameId,
          userId: list.userId,
          ranking: encodeRanking(list.ranking),
          guesses: encodeGuesses(list.guesses),
          rankedAt: list.rankedAt,
        };
        return guarded(
          db
            .insert(tierLists)
            .values(values)
            .onConflictDoUpdate({ target: [tierLists.gameId, tierLists.userId], set: values }),
        ).pipe(Effect.asVoid);
      },
      open: (game, at) =>
        guarded(
          db
            .update(tierGames)
            .set({ openedAt: at })
            .where(and(eq(tierGames.id, game), isNull(tierGames.openedAt))),
        ).pipe(Effect.asVoid),
      removeGame: (game) =>
        guarded(db.delete(tierGames).where(eq(tierGames.id, game))).pipe(Effect.asVoid),
      forgetPairs: (pairs) =>
        pairs.length === 0
          ? Effect.void
          : guarded(db.delete(tierGames).where(inArray(tierGames.pairId, [...pairs]))).pipe(
              Effect.asVoid,
            ),
    }),
  );

/** Build it once per request. */
export const TiersRepositoryLive = (binding: D1Database): Layer.Layer<TiersRepository> =>
  Layer.effect(TiersRepository, Effect.map(openDirectoryDatabase(binding), makeTiersRepository));

const unavailable = (reason: string) => (cause: unknown) => new TiersUnavailable({ reason, cause });

/**
 * Tier lists are open where `tier-lists` is on: for a pair, as the flags service decides for it;
 * for a caller with no pair, only once it is on for everyone. The dev stage ignores the flag, as
 * it ignores `plus`. Plus is `active` for any state but `None` and `Ended`, and `closed` wherever
 * the Plus gate is and for a caller with no pair. The same rule as the couple quiz.
 */
export const TiersAccessLive: Layer.Layer<
  TiersAccess,
  never,
  FlagsService | PairingRepository | PaymentsConfig | PlusGate | PlusService
> = Layer.effect(
  TiersAccess,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    const pairing = yield* PairingRepository;
    const gate = yield* PlusGate;
    const plus = yield* PlusService;
    const { devTools } = yield* PaymentsConfig;

    const pairOf = Effect.fn("TiersAccess.pairOf")(function* (userId: UserId) {
      const found = yield* pairing
        .findPair(userId)
        .pipe(Effect.mapError(unavailable("pairing-unavailable")));
      if (Option.isNone(found)) return undefined;
      const members = yield* pairing
        .findMembers(found.value)
        .pipe(Effect.mapError(unavailable("pairing-unavailable")));
      const partnerId = members.find((member) => member !== userId);
      return partnerId === undefined ? undefined : { pairId: found.value, partnerId };
    });

    const onForEveryone = flags.current.pipe(
      Effect.map((experiments) =>
        experiments.some(
          (experiment) =>
            experiment.key === tierListsKey &&
            !experiment.killed &&
            experiment.status === "running" &&
            experiment.default === "on",
        ),
      ),
      Effect.mapError(unavailable("flags-unavailable")),
    );

    return TiersAccess.of({
      pairOf,
      open: (pairId, appVersion) => {
        if (devTools) return Effect.succeed(true);
        if (pairId === undefined) return onForEveryone;
        return flags.explain(pairId, appVersion).pipe(
          Effect.map((decisions) =>
            decisions.some(({ key, variant }) => key === tierListsKey && variant === "on"),
          ),
          Effect.mapError(unavailable("flags-unavailable")),
        );
      },
      plusFor: (userId, pair, appVersion) =>
        Effect.gen(function* () {
          if (pair === undefined) return "closed" as const;
          const closed = yield* gate
            .closedFor(userId, pair.pairId, appVersion)
            .pipe(Effect.mapError(unavailable("plus-unavailable")));
          if (closed !== undefined) return "closed" as const;
          const view = yield* plus
            .view(userId, pair.pairId)
            .pipe(Effect.mapError(unavailable("plus-unavailable")));
          const lapsed = view.state._tag === "None" || view.state._tag === "Ended";
          return lapsed ? ("offered" as const) : ("active" as const);
        }),
    });
  }),
);

const forget = (env: WorkerEnv, pairs: ReadonlyArray<PairId>) =>
  TiersRepository.use((repository) => repository.forgetPairs(pairs)).pipe(
    Effect.provide(TiersRepositoryLive(env.DB)),
    Effect.orDie,
  );

/** Tier lists for two as a feature module (docs/tier-lists.md, docs/modules.md). */
export const tiersModule: PlatformModule = {
  key: tierListsKey,
  flags: [tierListsFlag],
  tables: [
    { name: "tier_games", table: tierGames, row: TierGameRow },
    { name: "tier_lists", table: tierLists, row: TierListRow },
  ],
  routes: (env) =>
    TiersRoutes.pipe(
      Layer.provide(TiersService.layer),
      Layer.provide(
        Layer.mergeAll(TiersRepositoryLive(env.DB), TiersAccessLive, TierGameIds.random),
      ),
    ),
  hooks: (env) => ({
    // A game means nothing without the other list, so it goes with the pair.
    pairEnded: (pairId) => forget(env, [pairId]),
    // The pair ends with the account; its partner keeps no half of a game.
    accountDeleted: (_userId, pairs) => forget(env, pairs),
  }),
};
