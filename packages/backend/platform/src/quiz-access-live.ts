import { Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PaymentsConfig } from "@billet/backend-payments/payments-config";
import { PlusGate } from "@billet/backend-payments/plus-gate";
import { PlusService } from "@billet/backend-payments/plus-service";
import { QuizAccess } from "@billet/backend-quiz/quiz-access";
import { QuizUnavailable } from "@billet/backend-quiz/quiz-error";

/** The registry key of the `pair-report` flag (docs/plus-pair.md#flags). */
const pairReportKey = "pair-report";

const unavailable = (reason: string) => (cause: unknown) => new QuizUnavailable({ reason, cause });

/**
 * The quiz is open where `pair-report` is on: for a pair, as the flags service decides for it; for
 * a caller with no pair, only once it is on for everyone (running, not killed, `on` by default),
 * as `web-claim` is. The dev stage ignores the flag, as it ignores `plus`. Plus counts as `active`
 * for any state but `None` and `Ended`, and is `closed` wherever the Plus gate is (the flag, a
 * declared minor) and for a caller with no pair.
 */
export const QuizAccessLive: Layer.Layer<
  QuizAccess,
  never,
  FlagsService | PairingRepository | PaymentsConfig | PlusGate | PlusService
> = Layer.effect(
  QuizAccess,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    const pairing = yield* PairingRepository;
    const gate = yield* PlusGate;
    const plus = yield* PlusService;
    const { devTools } = yield* PaymentsConfig;

    const pairOf = Effect.fn("QuizAccess.pairOf")(function* (userId: UserId) {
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
            experiment.key === pairReportKey &&
            !experiment.killed &&
            experiment.status === "running" &&
            experiment.default === "on",
        ),
      ),
      Effect.mapError(unavailable("flags-unavailable")),
    );

    return QuizAccess.of({
      pairOf,
      open: (pairId, appVersion) => {
        if (devTools) return Effect.succeed(true);
        if (pairId === undefined) return onForEveryone;
        return flags.explain(pairId, appVersion).pipe(
          Effect.map((decisions) =>
            decisions.some(({ key, variant }) => key === pairReportKey && variant === "on"),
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
