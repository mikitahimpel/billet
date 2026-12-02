import { Clock, Effect, Layer } from "effect";
import { declaresMinor } from "@billet/backend-onboarding/age-band";
import { OnboardingRepository } from "@billet/backend-onboarding/onboarding-repository";
import { PlusRepository } from "@billet/backend-payments/plus-repository";
import { PlusService } from "@billet/backend-payments/plus-service";
import { FlowsUnavailable } from "@billet/backend-flows/flows-error";
import { WebPlus } from "@billet/backend-flows/web-plus";

const unavailable = (reason: string) => (cause: unknown) => new FlowsUnavailable({ reason, cause });

/**
 * A claimed web checkout as Plus rows: `plus_subscriptions` with `source: "web"` under the
 * provider's subscription id, and a `plus_periods` row per paid period, so the pair entitlement,
 * parcels and refunds work as for the App Store.
 */
export const WebPlusLive: Layer.Layer<
  WebPlus,
  never,
  PlusRepository | PlusService | OnboardingRepository
> = Layer.effect(
  WebPlus,
  Effect.gen(function* () {
    const repository = yield* PlusRepository;
    const plus = yield* PlusService;
    const onboarding = yield* OnboardingRepository;
    return WebPlus.of({
      mayClaim: (userId) =>
        onboarding.answersOf(userId).pipe(
          Effect.map((answers) => !declaresMinor(answers)),
          Effect.mapError(unavailable("onboarding-unavailable")),
        ),
      bind: (userId, subscription) =>
        Effect.gen(function* () {
          const now = yield* Clock.currentTimeMillis;
          const stored = yield* repository.saveSubscription({
            originalTransactionId: subscription.subscriptionId,
            source: "web",
            userId,
            productId: subscription.productId,
            environment: subscription.environment,
            expiresAt: subscription.expiresAt,
            autoRenew: subscription.autoRenew,
            graceUntil: null,
            revokedAt: null,
            createdAt: now,
            updatedAt: now,
          });
          if (stored.userId !== userId) return "taken" as const;
          for (const period of subscription.periods) {
            yield* repository.savePeriod({
              transactionId: period.transactionId,
              originalTransactionId: subscription.subscriptionId,
              userId,
              productId: subscription.productId,
              purchasedAt: period.purchasedAt,
              expiresAt: period.expiresAt,
              revokedAt: period.revokedAt,
              trial: period.trial,
            });
          }
          return "bound" as const;
        }).pipe(Effect.mapError(unavailable("plus-unavailable"))),
      refund: (transactionId) =>
        plus.refundParcels(transactionId).pipe(Effect.mapError(unavailable("plus-unavailable"))),
    });
  }),
);
