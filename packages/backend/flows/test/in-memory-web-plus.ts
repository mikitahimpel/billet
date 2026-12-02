import { Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { WebPlus, type WebSubscription } from "../src/web-plus.ts";

export interface InMemoryWebPlus {
  readonly layer: Layer.Layer<WebPlus>;
  /** What each subscription was last bound as, by its id. */
  readonly bound: Map<string, { readonly userId: UserId; readonly subscription: WebSubscription }>;
  readonly refunded: Array<string>;
  readonly minors: Set<UserId>;
}

/** Plus as `WebPlus` sees it, in memory: the first account keeps a subscription. */
export const makeInMemoryWebPlus = (): InMemoryWebPlus => {
  const bound = new Map<string, { userId: UserId; subscription: WebSubscription }>();
  const refunded: Array<string> = [];
  const minors = new Set<UserId>();
  const layer = Layer.succeed(
    WebPlus,
    WebPlus.of({
      mayClaim: (userId) => Effect.sync(() => !minors.has(userId)),
      bind: (userId, subscription) =>
        Effect.sync(() => {
          const found = bound.get(subscription.subscriptionId);
          if (found !== undefined && found.userId !== userId) return "taken" as const;
          bound.set(subscription.subscriptionId, { userId, subscription });
          return "bound" as const;
        }),
      refund: (transactionId) => Effect.sync(() => void refunded.push(transactionId)),
    }),
  );
  return { layer, bound, refunded, minors };
};
