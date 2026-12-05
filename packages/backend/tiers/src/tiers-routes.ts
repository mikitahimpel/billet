import { Effect, Layer, Schema } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures, type RouteFailure } from "@billet/backend-auth/auth-routes";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { TierLibrary } from "@billet/contracts-tiers/tier-library";
import {
  DeleteOwnThemeRequest,
  SaveOwnThemeRequest,
  SaveTierListRequest,
  SaveTogetherRequest,
  StartTierGameRequest,
  TierGame,
  TierGameId,
  TierGameRequest,
  TiersHome,
} from "@billet/contracts-tiers/tiers-api";
import { tiersContract } from "@billet/contracts-tiers/tiers-contract";
import type {
  TiersConflict,
  TiersInvalid,
  TiersNeedsPlus,
  TiersNotFound,
  TiersUnavailable,
} from "./tiers-error.ts";
import { TiersService } from "./tiers-service.ts";

const respondError = HttpServerResponse.schemaJson(ApiError);
const respondHome = HttpServerResponse.schemaJson(TiersHome);
const respondGame = HttpServerResponse.schemaJson(TierGame);
const respondLibrary = HttpServerResponse.schemaJson(TierLibrary);

/** The library ships with the code, so a day's caching only spares the bytes. */
const libraryCache = { "cache-control": "private, max-age=86400" };

/** Lists are personal and change with every save. */
const noStore = { "cache-control": "no-store" };

const decodeGameId = Schema.decodeUnknownEffect(TierGameId);

const { routes } = tiersContract;

const respondTiersFailures = <R>(
  effect: Effect.Effect<
    HttpServerResponse.HttpServerResponse,
    RouteFailure | TiersNotFound | TiersInvalid | TiersConflict | TiersNeedsPlus | TiersUnavailable,
    R
  >,
) =>
  effect.pipe(
    Effect.catchTags({
      TiersNotFound: () => respondError(ApiError.cases.NotFound.make({}), { status: 404 }),
      TiersInvalid: () => respondError(ApiError.cases.InvalidRequest.make({}), { status: 400 }),
      TiersConflict: ({ reason }) =>
        Effect.annotateCurrentSpan("tiers.refused", reason).pipe(
          Effect.andThen(respondError(ApiError.cases.InvalidRequest.make({}), { status: 409 })),
        ),
      TiersNeedsPlus: () => respondError(ApiError.cases.InvalidRequest.make({}), { status: 403 }),
      TiersUnavailable: (error) =>
        Effect.logError("tiers unavailable", error).pipe(
          Effect.andThen(respondError(ApiError.cases.Unavailable.make({}), { status: 503 })),
        ),
    }),
    respondFailures,
  );

/**
 * Tier lists (docs/tier-lists.md#data-and-routes). Every route is a 404, before the body is read,
 * while tier lists are closed to the caller (`tier-lists`; always open on dev).
 */
export const TiersRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const tiers = yield* TiersService;
    const principal = principalOf(yield* AuthService);

    const caller = Effect.gen(function* () {
      const { userId } = yield* principal;
      const { appVersion } = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
      return yield* tiers.caller(userId, appVersion);
    });

    yield* router.add(
      routes.getTiers.method,
      routes.getTiers.path,
      Effect.gen(function* () {
        const who = yield* caller;
        return yield* respondHome(yield* tiers.home(who), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.startTierGame.method,
      routes.startTierGame.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(StartTierGameRequest);
        return yield* respondGame(yield* tiers.start(who, request), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.getTierGame.method,
      routes.getTierGame.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const params = yield* HttpRouter.params;
        const id = yield* decodeGameId(params["*"]);
        return yield* respondGame(yield* tiers.game(who, id), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.saveTierList.method,
      routes.saveTierList.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(SaveTierListRequest);
        return yield* respondGame(yield* tiers.saveList(who, request), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.dropTierGame.method,
      routes.dropTierGame.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const { game } = yield* HttpServerRequest.schemaBodyJson(TierGameRequest);
        return yield* respondHome(yield* tiers.drop(who, game), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.getTierLibrary.method,
      routes.getTierLibrary.path,
      Effect.gen(function* () {
        yield* caller;
        return yield* respondLibrary(tiers.library, { headers: libraryCache });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.saveOwnTheme.method,
      routes.saveOwnTheme.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(SaveOwnThemeRequest);
        return yield* respondHome(yield* tiers.saveTheme(who, request), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.deleteOwnTheme.method,
      routes.deleteOwnTheme.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(DeleteOwnThemeRequest);
        return yield* respondHome(yield* tiers.deleteTheme(who, request), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
    yield* router.add(
      routes.saveTogether.method,
      routes.saveTogether.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(SaveTogetherRequest);
        return yield* respondGame(yield* tiers.saveTogether(who, request), { headers: noStore });
      }).pipe(respondTiersFailures),
    );
  }),
).pipe(Layer.orDie);
