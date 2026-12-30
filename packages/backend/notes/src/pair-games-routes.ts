import { ByteSize, Effect, Layer } from "effect";
import {
  HttpIncomingMessage,
  HttpRouter,
  HttpServerRequest,
  HttpServerResponse,
} from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures, type RouteFailure } from "@billet/backend-auth/auth-routes";
import { PairGameRound } from "@billet/contracts-domain/pair-game";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { PairGameMoveRequest, PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import { routes } from "@billet/contracts-http-api/routes";
import { PairGamesService } from "./pair-games-service.ts";
import type {
  InvalidPairGame,
  NotesNotFound,
  NotesUnavailable,
  PlusNeeded,
} from "./notes-error.ts";

/** A move is two short ids and four small numbers. */
const bodySizeLimit = ByteSize.kibibytes(4);

const respondError = HttpServerResponse.schemaJson(ApiError);
const respondRounds = HttpServerResponse.schemaJson(PairGamesResponse);
const respondRound = HttpServerResponse.schemaJson(PairGameRound);
const headers = { "cache-control": "no-store" };

const respondPairGameFailures = <R>(
  effect: Effect.Effect<
    HttpServerResponse.HttpServerResponse,
    RouteFailure | NotesNotFound | InvalidPairGame | PlusNeeded | NotesUnavailable,
    R
  >,
) =>
  effect.pipe(
    Effect.catchTags({
      InvalidPairGame: () => respondError(ApiError.cases.InvalidRequest.make({}), { status: 400 }),
      // Only a caller at 1.2 or later is refused, and `ApiError` gains no case for it.
      PlusNeeded: () => respondError(ApiError.cases.InvalidRequest.make({}), { status: 403 }),
      NotesNotFound: () => respondError(ApiError.cases.NotFound.make({}), { status: 404 }),
      NotesUnavailable: (error) =>
        Effect.logError("pair games unavailable", error).pipe(
          Effect.andThen(respondError(ApiError.cases.Unavailable.make({}), { status: 503 })),
        ),
    }),
    respondFailures,
  );

/** The pair games routes of the API. Needs `AuthService` and `PairGamesService`. */
export const PairGamesRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const games = yield* PairGamesService;
    const principal = principalOf(yield* AuthService);

    yield* router.add(
      routes.getPairGames.method,
      routes.getPairGames.path,
      Effect.gen(function* () {
        const { userId } = yield* principal;
        return yield* respondRounds(yield* games.rounds(userId), { headers });
      }).pipe(respondPairGameFailures),
    );
    yield* router.add(
      routes.movePairGame.method,
      routes.movePairGame.path,
      Effect.gen(function* () {
        const { userId } = yield* principal;
        const request = yield* HttpServerRequest.schemaBodyJson(PairGameMoveRequest).pipe(
          Effect.provideService(HttpIncomingMessage.MaxBodySize, bodySizeLimit),
        );
        const { appVersion } = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
        return yield* respondRound(yield* games.move(userId, request, appVersion), { headers });
      }).pipe(respondPairGameFailures),
    );
  }),
).pipe(Layer.orDie);
