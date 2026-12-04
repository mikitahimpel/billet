import { Effect, Layer, Schema } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures, type RouteFailure } from "@billet/backend-auth/auth-routes";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { routes } from "@billet/contracts-http-api/routes";
import { FlowSlug } from "@billet/contracts-flows/flow";
import {
  QuizCatalogResponse,
  QuizPackRequest,
  QuizPackResponse,
  SaveQuizAnswersRequest,
} from "@billet/contracts-flows/quiz-api";
import type {
  QuizAnswersInvalid,
  QuizLocked,
  QuizNeedsPlus,
  QuizNotFound,
  QuizUnavailable,
} from "./quiz-error.ts";
import { QuizService } from "./quiz-service.ts";

const respondError = HttpServerResponse.schemaJson(ApiError);
const respondCatalog = HttpServerResponse.schemaJson(QuizCatalogResponse);
const respondPack = HttpServerResponse.schemaJson(QuizPackResponse);

/** Answers are personal and change with every save. */
const noStore = { "cache-control": "no-store" };

const decodeSlug = Schema.decodeUnknownEffect(FlowSlug);

const respondQuizFailures = <R>(
  effect: Effect.Effect<
    HttpServerResponse.HttpServerResponse,
    RouteFailure | QuizNotFound | QuizAnswersInvalid | QuizLocked | QuizNeedsPlus | QuizUnavailable,
    R
  >,
) =>
  effect.pipe(
    Effect.catchTags({
      QuizNotFound: () => respondError(ApiError.cases.NotFound.make({}), { status: 404 }),
      QuizAnswersInvalid: () =>
        respondError(ApiError.cases.InvalidRequest.make({}), { status: 400 }),
      QuizLocked: ({ reason }) =>
        Effect.annotateCurrentSpan("quiz.refused", reason).pipe(
          Effect.andThen(respondError(ApiError.cases.InvalidRequest.make({}), { status: 409 })),
        ),
      QuizNeedsPlus: () => respondError(ApiError.cases.InvalidRequest.make({}), { status: 403 }),
      QuizUnavailable: (error) =>
        Effect.logError("quiz unavailable", error).pipe(
          Effect.andThen(respondError(ApiError.cases.Unavailable.make({}), { status: 503 })),
        ),
    }),
    respondFailures,
  );

/**
 * The quiz in the Us tab (docs/plus-pair.md#data-and-routes). Every route is a 404, before the
 * body is read, while the quiz is closed to the caller (`pair-report`; always open on dev).
 */
export const QuizRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const quiz = yield* QuizService;
    const principal = principalOf(yield* AuthService);

    const caller = Effect.gen(function* () {
      const { userId } = yield* principal;
      const { appVersion } = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
      return yield* quiz.caller(userId, appVersion);
    });

    yield* router.add(
      routes.getQuiz.method,
      routes.getQuiz.path,
      Effect.gen(function* () {
        const who = yield* caller;
        return yield* respondCatalog(yield* quiz.catalog(who), { headers: noStore });
      }).pipe(respondQuizFailures),
    );
    yield* router.add(
      routes.getQuizPack.method,
      routes.getQuizPack.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const params = yield* HttpRouter.params;
        const slug = yield* decodeSlug(params["*"]);
        return yield* respondPack(yield* quiz.pack(who, slug), { headers: noStore });
      }).pipe(respondQuizFailures),
    );
    yield* router.add(
      routes.saveQuizAnswers.method,
      routes.saveQuizAnswers.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const request = yield* HttpServerRequest.schemaBodyJson(SaveQuizAnswersRequest);
        return yield* respondPack(yield* quiz.answer(who, request), { headers: noStore });
      }).pipe(respondQuizFailures),
    );
    yield* router.add(
      routes.restartQuiz.method,
      routes.restartQuiz.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const { pack } = yield* HttpServerRequest.schemaBodyJson(QuizPackRequest);
        return yield* respondPack(yield* quiz.restart(who, pack), { headers: noStore });
      }).pipe(respondQuizFailures),
    );
    yield* router.add(
      routes.deleteQuizAnswers.method,
      routes.deleteQuizAnswers.path,
      Effect.gen(function* () {
        const who = yield* caller;
        const { pack } = yield* HttpServerRequest.schemaBodyJson(QuizPackRequest);
        return yield* respondPack(yield* quiz.deleteMine(who, pack), { headers: noStore });
      }).pipe(respondQuizFailures),
    );
  }),
).pipe(Layer.orDie);
