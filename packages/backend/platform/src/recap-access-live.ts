import { Effect, Layer, Option, Schema } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { RecapTally } from "@billet/backend-pair-room/recap";
import { PaymentsConfig } from "@billet/backend-payments/payments-config";
import { PlusGate } from "@billet/backend-payments/plus-gate";
import { PlusService } from "@billet/backend-payments/plus-service";
import { QuizRepository } from "@billet/backend-quiz/quiz-repository";
import { RecapAccess } from "@billet/backend-recap/recap-access";
import { RecapUnavailable } from "@billet/backend-recap/recap-error";
import type { PairRoom } from "./pair-room-durable-object.ts";

/** The registry key of the `weekly-recap` flag (docs/weekly-recap.md). */
const weeklyRecapKey = "weekly-recap";

const decodeTally = Schema.decodeUnknownEffect(Schema.NullOr(RecapTally));

const unavailable = (reason: string) => (cause: unknown) => new RecapUnavailable({ reason, cause });

/**
 * The recap is open where `weekly-recap` is on for the pair; the dev stage ignores the flag, as it
 * ignores `plus` and `pair-report`. Plus is decided as for the quiz's reading (`QuizAccessLive`):
 * `closed` wherever the Plus gate is, `offered` with no subscription or an ended one.
 */
export const RecapAccessLive = (
  rooms: DurableObjectNamespace<PairRoom>,
): Layer.Layer<
  RecapAccess,
  never,
  FlagsService | PairingRepository | PaymentsConfig | PlusGate | PlusService | QuizRepository
> =>
  Layer.effect(
    RecapAccess,
    Effect.gen(function* () {
      const flags = yield* FlagsService;
      const pairing = yield* PairingRepository;
      const gate = yield* PlusGate;
      const plus = yield* PlusService;
      const quiz = yield* QuizRepository;
      const { devTools } = yield* PaymentsConfig;

      const pairOf = Effect.fn("RecapAccess.pairOf")(function* (userId: UserId) {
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

      return RecapAccess.of({
        pairOf,
        open: (pairId, appVersion) =>
          devTools
            ? Effect.succeed(true)
            : flags.explain(pairId, appVersion).pipe(
                Effect.map((decisions) =>
                  decisions.some(({ key, variant }) => key === weeklyRecapKey && variant === "on"),
                ),
                Effect.mapError(unavailable("flags-unavailable")),
              ),
        plusFor: (userId, pair, appVersion) =>
          Effect.gen(function* () {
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
        // RPC erases brands from the stub's types, so the reply is decoded as it comes back.
        tally: (pairId, at) =>
          Effect.tryPromise(() => rooms.getByName(pairId).recapTally(at)).pipe(
            Effect.flatMap(decodeTally),
            Effect.map((tally) => tally ?? undefined),
            Effect.mapError(unavailable("room-unavailable")),
          ),
        quizzesBetween: ({ pairId, userId, partnerId }, from, until) =>
          quiz.allAnswersOf([userId, partnerId]).pipe(
            Effect.map((answers) => {
              const inPair = answers.filter((answer) => answer.pairId === pairId);
              const packs = new Set(inPair.map((answer) => answer.pack));
              return [...packs].filter((pack) => {
                const both = inPair.filter((answer) => answer.pack === pack);
                const people = new Set(both.map((answer) => answer.userId));
                if (people.size < 2) return false;
                const finished = Math.max(...both.map((answer) => answer.answeredAt));
                return finished >= from && finished < until;
              }).length;
            }),
            Effect.mapError(unavailable("quiz-unavailable")),
          ),
      });
    }),
  );
