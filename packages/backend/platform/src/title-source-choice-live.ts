import { Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PaymentsConfig } from "@billet/backend-payments/payments-config";
import { TitleSourceChoice } from "@billet/backend-titles/title-source";

/** The registry key of the `titles-free` flag (docs/titles-source.md#flag). */
export const titlesFreeKey = "titles-free";

/**
 * Wikidata where `titles-free` is on: for a pair, as the flags service decides for it; for a
 * caller with no pair, only once it is on for everyone. The dev stage always gets Wikidata. When
 * the flags or the pairing can't be read the caller gets TMDB, so a search never fails on them.
 */
export const TitleSourceChoiceLive: Layer.Layer<
  TitleSourceChoice,
  never,
  FlagsService | PairingRepository | PaymentsConfig
> = Layer.effect(
  TitleSourceChoice,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    const pairing = yield* PairingRepository;
    const { devTools } = yield* PaymentsConfig;

    const onForEveryone = flags.current.pipe(
      Effect.map((experiments) =>
        experiments.some(
          (experiment) =>
            experiment.key === titlesFreeKey &&
            !experiment.killed &&
            experiment.status === "running" &&
            experiment.default === "on",
        ),
      ),
    );

    const onForCaller = (userId: UserId, appVersion: string) =>
      Effect.gen(function* () {
        const pairId = yield* pairing.findPair(userId);
        if (Option.isNone(pairId)) return yield* onForEveryone;
        const decisions = yield* flags.explain(pairId.value, appVersion);
        return decisions.some(({ key, variant }) => key === titlesFreeKey && variant === "on");
      });

    return TitleSourceChoice.of({
      forCaller: (userId, appVersion) => {
        if (devTools) return Effect.succeed("wikidata");
        return onForCaller(userId, appVersion).pipe(
          Effect.map((on) => (on ? "wikidata" : "tmdb")),
          Effect.orElseSucceed(() => "tmdb" as const),
        );
      },
    });
  }),
);
