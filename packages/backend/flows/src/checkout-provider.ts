import { Context, Data, Effect, Layer } from "effect";
import type { PlusProduct } from "@billet/contracts-domain/plus";
import type { OfferId } from "@billet/contracts-flows/offers";
import type { CheckoutReference } from "@billet/contracts-flows/web-api";

/** The provider cannot start or change a checkout; `no-provider` when the stage has none. */
export class CheckoutUnavailable extends Data.TaggedError("CheckoutUnavailable")<{
  readonly reason: string;
  readonly cause?: unknown;
}> {}

/** A webhook whose signature does not check out. */
export class BadSignature extends Data.TaggedError("BadSignature")<{}> {}

/**
 * What a provider tells us, in our words. Every event names our `reference`, the only thing the
 * provider carries for us. Times are epoch milliseconds.
 */
export type CheckoutEvent = Data.TaggedEnum<{
  Paid: {
    readonly reference: CheckoutReference;
    readonly subscription: string;
    readonly transactionId: string;
    readonly purchasedAt: number;
    readonly expiresAt: number;
    readonly trial: boolean;
  };
  Renewed: {
    readonly reference: CheckoutReference;
    readonly transactionId: string;
    readonly purchasedAt: number;
    readonly expiresAt: number;
  };
  /** Renewal turned off; Plus runs to the end of the period. */
  Cancelled: { readonly reference: CheckoutReference };
  Refunded: { readonly reference: CheckoutReference; readonly transactionId: string };
  /** The subscription is over, whatever the period said. */
  Ended: { readonly reference: CheckoutReference; readonly at: number };
}>;
export const CheckoutEvent = Data.taggedEnum<CheckoutEvent>();

export interface CheckoutStart {
  readonly offer: OfferId;
  readonly product: PlusProduct;
  readonly reference: CheckoutReference;
  readonly adult: true;
  /** Where a finished checkout lands, and where "back" leads. */
  readonly successUrl: string;
  readonly cancelUrl: string;
}

/** A webhook as it arrived: lower-case header names, the body as sent (signatures cover it). */
export interface WebhookDelivery {
  readonly headers: Readonly<Record<string, string | undefined>>;
  readonly body: string;
}

/** A payment provider, so none leaks into the routes (docs/web-flows.md#checkout). */
export class CheckoutProvider extends Context.Service<
  CheckoutProvider,
  {
    /** `Mock`, or the provider's name; stored with each checkout and subscription. */
    readonly name: string;
    /** A hosted checkout for one plan. */
    readonly start: (
      input: CheckoutStart,
    ) => Effect.Effect<{ readonly url: string }, CheckoutUnavailable>;
    /** Signature checked; events of kinds we do not know are left out, not failed. */
    readonly parseWebhook: (
      delivery: WebhookDelivery,
    ) => Effect.Effect<ReadonlyArray<CheckoutEvent>, BadSignature>;
  }
>()("@billet/backend-flows/CheckoutProvider") {}

/** Every stage but dev: the paywall says "Not on sale yet" and keeps the free path. */
export const NoCheckout: Layer.Layer<CheckoutProvider> = Layer.succeed(
  CheckoutProvider,
  CheckoutProvider.of({
    name: "None",
    start: () => Effect.fail(new CheckoutUnavailable({ reason: "no-provider" })),
    parseWebhook: () => Effect.fail(new BadSignature()),
  }),
);
