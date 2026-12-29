import { Effect, Layer } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures, type RouteFailure } from "@billet/backend-auth/auth-routes";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { PlayResponse } from "@billet/contracts-http-api/play";
import { routes } from "@billet/contracts-http-api/routes";
import { PlayService } from "./play-service.ts";
import type { NotesNotFound, NotesUnavailable } from "./notes-error.ts";

const respondError = HttpServerResponse.schemaJson(ApiError);
const respondPlay = HttpServerResponse.schemaJson(PlayResponse);
const headers = { "cache-control": "no-store" };

const respondPlayFailures = <R>(
  effect: Effect.Effect<
    HttpServerResponse.HttpServerResponse,
    RouteFailure | NotesNotFound | NotesUnavailable,
    R
  >,
) =>
  effect.pipe(
    Effect.catchTags({
      NotesNotFound: () => respondError(ApiError.cases.NotFound.make({}), { status: 404 }),
      NotesUnavailable: (error) =>
        Effect.logError("play unavailable", error).pipe(
          Effect.andThen(respondError(ApiError.cases.Unavailable.make({}), { status: 503 })),
        ),
    }),
    respondFailures,
  );

/** The chest's route of the API. Needs `AuthService` and `PlayService`. */
export const PlayRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const play = yield* PlayService;
    const principal = principalOf(yield* AuthService);

    yield* router.add(
      routes.getPlay.method,
      routes.getPlay.path,
      Effect.gen(function* () {
        const { userId } = yield* principal;
        const { appVersion } = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
        return yield* respondPlay(yield* play.view(userId, appVersion), { headers });
      }).pipe(respondPlayFailures),
    );
  }),
).pipe(Layer.orDie);
