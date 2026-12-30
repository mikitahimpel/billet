import { Effect, Layer } from "effect";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { compareAppVersions } from "@billet/backend-flags/targeting";
import { NotesUnavailable } from "@billet/backend-notes/notes-error";
import { PlayAccess } from "@billet/backend-notes/play-access";
import { PaymentsConfig } from "@billet/backend-payments/payments-config";
import { PlusGate } from "@billet/backend-payments/plus-gate";
import { PlusService } from "@billet/backend-payments/plus-service";

/** The registry key of the `play-place` flag (docs/games-in-room.md#flag). */
export const playPlaceKey = "play-place";

/**
 * The first build that shows the chest and knows a refused start. Below it nothing is locked, on
 * every stage, so app 1.0 and 1.1 never meet a refusal.
 */
export const playPlaceFirstBuild = "1.2";

const unavailable = (reason: string) => (cause: unknown) => new NotesUnavailable({ reason, cause });

/** Unparseable or absent versions count as older builds. */
const knowsThePlace = (appVersion: string) =>
  (compareAppVersions(appVersion, playPlaceFirstBuild) ?? -1) >= 0;

/**
 * The place is open where `play-place` is on for the pair and the caller is on 1.2 or later; the
 * dev stage ignores the flag, as it ignores `plus`. Plus counts as `active` for any state but
 * `None` and `Ended`, and is `closed` wherever the Plus gate is (the flag, a declared minor), as
 * for the quiz.
 */
export const PlayAccessLive: Layer.Layer<
  PlayAccess,
  never,
  FlagsService | PaymentsConfig | PlusGate | PlusService
> = Layer.effect(
  PlayAccess,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    const gate = yield* PlusGate;
    const plus = yield* PlusService;
    const { devTools } = yield* PaymentsConfig;

    return PlayAccess.of({
      open: (pairId, appVersion) => {
        if (!knowsThePlace(appVersion)) return Effect.succeed(false);
        if (devTools) return Effect.succeed(true);
        return flags.explain(pairId, appVersion).pipe(
          Effect.map((decisions) =>
            decisions.some(({ key, variant }) => key === playPlaceKey && variant === "on"),
          ),
          Effect.mapError(unavailable("flags-unavailable")),
        );
      },
      plusFor: (userId, pairId, appVersion) =>
        Effect.gen(function* () {
          const closed = yield* gate
            .closedFor(userId, pairId, appVersion)
            .pipe(Effect.mapError(unavailable("plus-unavailable")));
          if (closed !== undefined) return "closed" as const;
          const view = yield* plus
            .view(userId, pairId)
            .pipe(Effect.mapError(unavailable("plus-unavailable")));
          const lapsed = view.state._tag === "None" || view.state._tag === "Ended";
          return lapsed ? ("offered" as const) : ("active" as const);
        }),
    });
  }),
);
