import { Context, Effect, Layer, Schema } from "effect";
import { Mac } from "effect/crypto";
import { CheckoutReference, flowRoutes } from "@billet/contracts-flows/web-api";
import {
  BadSignature,
  type CheckoutEvent,
  CheckoutProvider,
  type WebhookDelivery,
} from "./checkout-provider.ts";

export const mockProviderName = "Mock";
export const mockSignatureHeader = "x-mock-signature";

const MockEvent = Schema.Union([
  Schema.TaggedStruct("Paid", {
    reference: CheckoutReference,
    subscription: Schema.String,
    transactionId: Schema.String,
    purchasedAt: Schema.Int,
    expiresAt: Schema.Int,
    trial: Schema.Boolean,
  }),
  Schema.TaggedStruct("Renewed", {
    reference: CheckoutReference,
    transactionId: Schema.String,
    purchasedAt: Schema.Int,
    expiresAt: Schema.Int,
  }),
  Schema.TaggedStruct("Cancelled", { reference: CheckoutReference }),
  Schema.TaggedStruct("Refunded", { reference: CheckoutReference, transactionId: Schema.String }),
  Schema.TaggedStruct("Ended", { reference: CheckoutReference, at: Schema.Int }),
]);
const MockBody = Schema.Struct({ events: Schema.Array(MockEvent) });
const encodeBody = Schema.encodeSync(Schema.fromJsonString(MockBody));
const decodeBody = Schema.decodeUnknownEffect(Schema.fromJsonString(MockBody));

const encoder = new TextEncoder();
const hex = (bytes: Uint8Array) =>
  Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
const HEX_PAIR = /^(?:[0-9a-f]{2})+$/;
const bytesOfHex = (text: string) =>
  HEX_PAIR.test(text)
    ? Uint8Array.from(text.match(/../g) ?? [], (pair) => Number.parseInt(pair, 16))
    : new Uint8Array();

/**
 * The key the mock signs its webhooks with. It is made afresh for every request the Worker
 * serves, so only the mock page's own button, in the same request, can produce a webhook that
 * checks out; nothing outside can forge one, and there is no secret to keep.
 */
class MockKey extends Context.Service<MockKey, Mac.Key>()("@billet/backend-flows/MockKey") {}

/** Turns the mock page's button into a signed webhook, as a provider would send it. */
export class MockWebhook extends Context.Service<
  MockWebhook,
  {
    readonly delivery: (events: ReadonlyArray<CheckoutEvent>) => Effect.Effect<WebhookDelivery>;
  }
>()("@billet/backend-flows/MockWebhook") {}

const keyLayer = Layer.effect(
  MockKey,
  Effect.gen(function* () {
    const mac = yield* Mac.Mac;
    return yield* Effect.orDie(mac.generateKey(Mac.hmacSha256));
  }),
);

/** The mock's hosted page for one checkout: `<api>/v1/flows/mock-checkout/<reference>`. */
export const mockCheckoutUrl = (apiOrigin: string, reference: CheckoutReference) =>
  `${apiOrigin}${flowRoutes.mockCheckoutPage.path.replace("*", reference)}`;

const providerLayer = (apiOrigin: string) =>
  Layer.effect(
    CheckoutProvider,
    Effect.gen(function* () {
      const mac = yield* Mac.Mac;
      const key = yield* MockKey;
      return CheckoutProvider.of({
        name: mockProviderName,
        start: ({ reference }) => Effect.succeed({ url: mockCheckoutUrl(apiOrigin, reference) }),
        parseWebhook: ({ headers, body }) =>
          Effect.gen(function* () {
            const tag = bytesOfHex(headers[mockSignatureHeader] ?? "");
            const valid = yield* mac
              .verify(key, tag, encoder.encode(body))
              .pipe(Effect.orElseSucceed(() => false));
            if (!valid) return yield* new BadSignature();
            const { events } = yield* decodeBody(body).pipe(
              Effect.mapError(() => new BadSignature()),
            );
            const parsed: ReadonlyArray<CheckoutEvent> = events;
            return parsed;
          }),
      });
    }),
  );

const webhookLayer = Layer.effect(
  MockWebhook,
  Effect.gen(function* () {
    const mac = yield* Mac.Mac;
    const key = yield* MockKey;
    return MockWebhook.of({
      delivery: (events) =>
        Effect.gen(function* () {
          const body = encodeBody({ events: events.map((event) => ({ ...event })) });
          const tag = yield* Effect.orDie(mac.sign(key, encoder.encode(body)));
          return { headers: { [mockSignatureHeader]: hex(tag) }, body };
        }),
    });
  }),
);

/** Dev and local only: a checkout page that says plainly that it is a test. */
export const MockCheckout = (
  apiOrigin: string,
): Layer.Layer<CheckoutProvider | MockWebhook, never, Mac.Mac> =>
  Layer.mergeAll(providerLayer(apiOrigin), webhookLayer).pipe(Layer.provideMerge(keyLayer));
