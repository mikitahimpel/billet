import { Effect, Layer } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures } from "@billet/backend-auth/auth-routes";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { WeeklyRecapResponse } from "@billet/contracts-http-api/recap";
import { routes } from "@billet/contracts-http-api/routes";
import { RecapService } from "./recap-service.ts";

const respondError = HttpServerResponse.schemaJson(ApiError);
const respondRecap = HttpServerResponse.schemaJson(WeeklyRecapResponse);

/** Changes with every note and with the pair's Plus. */
const noStore = { "cache-control": "no-store" };

/** The weekly recap on the Us tab (docs/weekly-recap.md). 404 while `weekly-recap` is off. */
export const RecapRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const recap = yield* RecapService;
    const principal = principalOf(yield* AuthService);

    yield* router.add(
      routes.getRecap.method,
      routes.getRecap.path,
      Effect.gen(function* () {
        const { userId } = yield* principal;
        const { appVersion } = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
        return yield* respondRecap(yield* recap.week(userId, appVersion), { headers: noStore });
      }).pipe(
        Effect.catchTags({
          RecapNotFound: () => respondError(ApiError.cases.NotFound.make({}), { status: 404 }),
          RecapUnavailable: (error) =>
            Effect.logError("recap unavailable", error).pipe(
              Effect.andThen(respondError(ApiError.cases.Unavailable.make({}), { status: 503 })),
            ),
        }),
        respondFailures,
      ),
    );
  }),
).pipe(Layer.orDie);
