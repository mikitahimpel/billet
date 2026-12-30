import { Clock, Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { WeeklyRecapResponse } from "@billet/contracts-http-api/recap";
import { RecapAccess } from "./recap-access.ts";
import { RecapNotFound, type RecapUnavailable } from "./recap-error.ts";
import { weeklyRecapOf } from "./recap-insights.ts";

/** Every read starts from the caller's pair in D1, never from one the client names. */
export class RecapService extends Context.Service<
  RecapService,
  {
    /** The pair's last complete week. */
    readonly week: (
      userId: UserId,
      appVersion: string,
    ) => Effect.Effect<WeeklyRecapResponse, RecapNotFound | RecapUnavailable>;
  }
>()("@billet/backend-recap/RecapService") {
  static readonly layer: Layer.Layer<RecapService, never, RecapAccess> = Layer.effect(
    RecapService,
    Effect.gen(function* () {
      const access = yield* RecapAccess;

      const week = Effect.fn("RecapService.week")(function* (userId: UserId, appVersion: string) {
        const pair = yield* access.pairOf(userId);
        if (pair === undefined) return yield* Effect.fail(new RecapNotFound());
        const open = yield* access.open(pair.pairId, appVersion);
        if (!open) return yield* Effect.fail(new RecapNotFound());
        const now = yield* Clock.currentTimeMillis;
        const tally = yield* access.tally(pair.pairId, now);
        if (tally === undefined) return yield* Effect.fail(new RecapNotFound());
        const quizzes = yield* access.quizzesBetween({ ...pair, userId }, tally.from, tally.until);
        const plus = yield* access.plusFor(userId, pair, appVersion);
        return weeklyRecapOf(tally, quizzes, plus);
      });

      return RecapService.of({ week });
    }),
  );
}
