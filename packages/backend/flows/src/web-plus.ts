import { Context, type Effect } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { WebPeriod } from "./flow-run-store.ts";
import type { FlowsUnavailable } from "./flows-error.ts";

/** A web subscription as Plus keeps it: `plus_subscriptions` with `source: "web"`. */
export interface WebSubscription {
  readonly subscriptionId: string;
  readonly productId: string;
  /** The provider's name, kept where Apple's environment goes. */
  readonly environment: string;
  readonly expiresAt: number;
  readonly autoRenew: boolean;
  readonly periods: ReadonlyArray<WebPeriod>;
}

/**
 * Where a claimed web subscription lands, so every Plus rule (one parcel a month, overlap,
 * refunds) applies unchanged (docs/subscription.md#one-pair-entitlement-any-source).
 */
export class WebPlus extends Context.Service<
  WebPlus,
  {
    /** False for an account that said it is 13 to 17: it is never given Plus. */
    readonly mayClaim: (userId: UserId) => Effect.Effect<boolean, FlowsUnavailable>;
    /**
     * Writes the subscription and its periods for `userId`, again after every change. The first
     * account keeps it: `taken` when it is bound to another.
     */
    readonly bind: (
      userId: UserId,
      subscription: WebSubscription,
    ) => Effect.Effect<"bound" | "taken", FlowsUnavailable>;
    /** A refunded period: its opened parcels are owed back, as for Apple's refunds. */
    readonly refund: (transactionId: string) => Effect.Effect<void, FlowsUnavailable>;
  }
>()("@billet/backend-flows/WebPlus") {}
