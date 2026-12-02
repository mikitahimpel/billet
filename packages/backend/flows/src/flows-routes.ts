import { ByteSize, Clock, Effect, Layer, Option, Schema } from "effect";
import {
  type HttpServerError,
  HttpIncomingMessage,
  HttpRouter,
  HttpServerRequest,
  HttpServerResponse,
} from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures } from "@billet/backend-auth/auth-routes";
import { plusProductOf } from "@billet/contracts-domain/plus";
import { Flow, FlowSlug } from "@billet/contracts-flows/flow";
import {
  CheckoutReference,
  ClaimCodeRequest,
  ClaimCodeResponse,
  ClaimRequest,
  ClaimResponse,
  CompareRequest,
  FlowApiError,
  FlowVersion,
  flowRoutes,
  KeepAnswersRequest,
  MakePartnerLinkRequest,
  OpenPartnerLinkRequest,
  OpenPartnerLinkResponse,
  PartnerLinkResponse,
  ResultResponse,
  RunKey,
  SendEventsRequest,
  StartCheckoutRequest,
  StartCheckoutResponse,
  StartRunRequest,
  StartRunResponse,
} from "@billet/contracts-flows/web-api";
import { ShortComparison } from "@billet/contracts-flows/report";
import { type BadSignature, CheckoutEvent } from "./checkout-provider.ts";
import { ClaimSwitch, FlowsSwitch, requireOpen } from "./flows-config.ts";
import {
  FlowNotFound,
  type FlowInvalid,
  type FlowNotAllowed,
  type FlowNotOnSale,
  type FlowNotReady,
  type FlowsUnavailable,
  type FlowTaken,
} from "./flows-error.ts";
import { FlowsService } from "./flows-service.ts";
import { MockWebhook } from "./mock-checkout.ts";

const DAY_MS = 86_400_000;
/** The mock's month: close enough for a test page, which no money depends on. */
const MOCK_MONTH_DAYS = 30;
/** Answers for ten questions are a few KB; the limit leaves room and stops a flood. */
const bodyLimit = ByteSize.kibibytes(64);
/** A published version never changes; the cache only spares D1. */
const versionCacheSeconds = 300;

/**
 * Any site may call the flow routes: they hold no cookie or ambient authority, every token is in
 * the body, and the landing lives on another origin than the API.
 */
const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST",
  "access-control-allow-headers": "content-type",
  "access-control-max-age": "86400",
};
const noStore = { ...corsHeaders, "cache-control": "no-store" };

/** The answer to a browser's preflight for a flow route; undefined for any other request. */
export const flowPreflight = (request: Request): Response | undefined => {
  const { pathname } = new URL(request.url);
  if (request.method !== "OPTIONS" || !pathname.startsWith("/v1/flows/")) return undefined;
  return new Response(null, { status: 204, headers: corsHeaders });
};

const respondError = HttpServerResponse.schemaJson(FlowApiError);
// Encoding one of our own error cases cannot fail.
const fail = (error: FlowApiError, status: number) =>
  Effect.orDie(respondError(error, { status, headers: noStore }));
const respondJson = <A, I>(schema: Schema.Codec<A, I>) => {
  const respond = HttpServerResponse.schemaJson(schema);
  return (value: A) => respond(value, { headers: noStore });
};
const accepted = () => HttpServerResponse.empty({ status: 204, headers: noStore });

const invalidShape = { message: "The request is not in the expected shape." };

type FlowFailure =
  | FlowNotFound
  | FlowInvalid
  | FlowNotAllowed
  | FlowNotOnSale
  | FlowNotReady
  | FlowTaken
  | FlowsUnavailable
  | BadSignature
  | Schema.SchemaError
  | HttpServerError.HttpServerError;

const flowFailureTags: ReadonlySet<string> = new Set<FlowFailure["_tag"]>([
  "FlowNotFound",
  "FlowInvalid",
  "FlowNotAllowed",
  "FlowNotOnSale",
  "FlowNotReady",
  "FlowTaken",
  "FlowsUnavailable",
  "BadSignature",
  "SchemaError",
  "HttpServerError",
]);

const isFlowFailure = (error: unknown): error is FlowFailure =>
  typeof error === "object" &&
  error !== null &&
  "_tag" in error &&
  typeof error._tag === "string" &&
  flowFailureTags.has(error._tag);

/** Each failure as its `FlowApiError`; a storage error is logged by its label only. */
const respondFlowFailure = (error: FlowFailure) => {
  switch (error._tag) {
    case "FlowNotFound":
      return fail(FlowApiError.cases.NotFound.make({}), 404);
    case "FlowInvalid":
      return fail(FlowApiError.cases.Invalid.make({ message: error.message }), 400);
    case "FlowNotAllowed":
      return fail(FlowApiError.cases.NotAllowed.make({}), 403);
    case "FlowNotOnSale":
      return fail(FlowApiError.cases.NotOnSale.make({}), 503);
    case "FlowNotReady":
      return fail(FlowApiError.cases.NotReady.make({}), 409);
    case "FlowTaken":
      return fail(FlowApiError.cases.Taken.make({}), 409);
    case "BadSignature":
      return fail(FlowApiError.cases.Invalid.make({ message: "bad signature" }), 401);
    case "SchemaError":
    case "HttpServerError":
      return fail(FlowApiError.cases.Invalid.make(invalidShape), 400);
    case "FlowsUnavailable":
      return Effect.logError("flows unavailable", error.reason, error.cause).pipe(
        Effect.andThen(fail(FlowApiError.cases.Unavailable.make({}), 503)),
      );
  }
};

/** Answers every flow failure; any other error (a sign-in's) goes on to the next handler. */
const respondFlowFailures = <A, E, R>(
  effect: Effect.Effect<A, E, R>,
): Effect.Effect<A | HttpServerResponse.HttpServerResponse, Exclude<E, FlowFailure>, R> =>
  Effect.catch(effect, (error) =>
    isFlowFailure(error)
      ? respondFlowFailure(error)
      : // Not a flow failure, so it is one of E's other members.
        Effect.fail(error as Exclude<E, FlowFailure>),
  );

const body = <A>(schema: Schema.ConstraintDecoder<A, never>) =>
  HttpServerRequest.schemaBodyJson(schema).pipe(
    Effect.provideService(HttpIncomingMessage.MaxBodySize, bodyLimit),
  );

const decodeSlug = Schema.decodeUnknownOption(FlowSlug);
const decodeVersion = Schema.decodeUnknownOption(
  Schema.NumberFromString.pipe(Schema.decodeTo(FlowVersion)),
);
const decodeReference = Schema.decodeUnknownOption(CheckoutReference);
const encodeFlow = Schema.encodeSync(Flow);

/** The path after a route's `*`, split on `/`. */
const tailOf = (url: string, route: { readonly path: string }) =>
  new URL(url, "http://billet.invalid").pathname
    .slice(route.path.length - 1)
    .split("/")
    .filter((part) => part.length > 0);

const respondPage = (html: string) =>
  HttpServerResponse.text(html, {
    contentType: "text/html; charset=utf-8",
    headers: { "cache-control": "no-store", "x-robots-tag": "noindex" },
  });

const MockOutcome = Schema.Struct({ outcome: Schema.Literals(["pay", "fail", "cancel"]) });

const mockPage = (productId: string, message: string) => `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>Test checkout</title></head>
<body style="font-family: system-ui, sans-serif; max-width: 28rem; margin: 3rem auto; padding: 0 1rem">
<h1>Test checkout. No money moves.</h1>
<p>${message}</p>
<p>Plan: <code>${productId}</code></p>
<form method="post">
<button name="outcome" value="pay">Pay</button>
<button name="outcome" value="fail">Fail</button>
<button name="outcome" value="cancel">Cancel</button>
</form></body></html>`;

/**
 * The public flow routes (docs/web-flows.md). While the `web-flows` switch is off each answers
 * 404 before reading its body; the claim routes also wait for the `web-claim` switch. The mock checkout's page exists only where `MockWebhook` does.
 */
export const FlowsRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const flows = yield* FlowsService;
    const principal = principalOf(yield* AuthService);
    const mock = yield* Effect.serviceOption(MockWebhook);
    const open = requireOpen(yield* FlowsSwitch);
    const claimOpen = requireOpen(yield* ClaimSwitch);

    yield* router.add(
      flowRoutes.startRun.method,
      flowRoutes.startRun.path,
      Effect.gen(function* () {
        yield* open;
        const { slug } = yield* body(StartRunRequest);
        return yield* respondJson(StartRunResponse)(yield* flows.startRun(slug));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.getVersion.method,
      flowRoutes.getVersion.path,
      Effect.gen(function* () {
        yield* open;
        const request = yield* HttpServerRequest.HttpServerRequest;
        const [slugText, versionText, ...rest] = tailOf(request.url, flowRoutes.getVersion);
        const slug = decodeSlug(slugText);
        const version = decodeVersion(versionText);
        if (Option.isNone(slug) || Option.isNone(version) || rest.length > 0) {
          return yield* fail(FlowApiError.cases.NotFound.make({}), 404);
        }
        const flow = yield* flows.publishedVersion(slug.value, version.value);
        return HttpServerResponse.text(JSON.stringify(encodeFlow(flow)), {
          contentType: "application/json",
          headers: { ...corsHeaders, "cache-control": `public, max-age=${versionCacheSeconds}` },
        });
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.sendEvents.method,
      flowRoutes.sendEvents.path,
      Effect.gen(function* () {
        yield* open;
        yield* flows.sendEvents(yield* body(SendEventsRequest));
        return accepted();
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.keepAnswers.method,
      flowRoutes.keepAnswers.path,
      Effect.gen(function* () {
        yield* open;
        yield* flows.keepAnswers(yield* body(KeepAnswersRequest));
        return accepted();
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.compare.method,
      flowRoutes.compare.path,
      Effect.gen(function* () {
        yield* open;
        const { partner, age, answers } = yield* body(CompareRequest);
        return yield* respondJson(ShortComparison)(yield* flows.compare(partner, age, answers));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.makePartnerLink.method,
      flowRoutes.makePartnerLink.path,
      Effect.gen(function* () {
        yield* open;
        const { run } = yield* body(MakePartnerLinkRequest);
        return yield* respondJson(PartnerLinkResponse)(yield* flows.makePartnerLink(run));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.openPartnerLink.method,
      flowRoutes.openPartnerLink.path,
      Effect.gen(function* () {
        yield* open;
        const { token } = yield* body(OpenPartnerLinkRequest);
        return yield* respondJson(OpenPartnerLinkResponse)(yield* flows.openPartnerLink(token));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.getResult.method,
      flowRoutes.getResult.path,
      Effect.gen(function* () {
        yield* open;
        return yield* respondJson(ResultResponse)(yield* flows.result(yield* body(RunKey)));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.deleteAnswers.method,
      flowRoutes.deleteAnswers.path,
      Effect.gen(function* () {
        yield* open;
        yield* flows.deleteAnswers(yield* body(RunKey));
        return accepted();
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.startCheckout.method,
      flowRoutes.startCheckout.path,
      Effect.gen(function* () {
        yield* open;
        const request = yield* body(StartCheckoutRequest);
        return yield* respondJson(StartCheckoutResponse)(yield* flows.startCheckout(request));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.claimCode.method,
      flowRoutes.claimCode.path,
      Effect.gen(function* () {
        yield* open;
        const { reference } = yield* body(ClaimCodeRequest);
        return yield* respondJson(ClaimCodeResponse)(yield* flows.claimCode(reference));
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.webhook.method,
      flowRoutes.webhook.path,
      Effect.gen(function* () {
        yield* open;
        const request = yield* HttpServerRequest.HttpServerRequest;
        const text = yield* request.text;
        yield* flows.receiveWebhook({ headers: request.headers, body: text });
        return accepted();
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.claimOpen.method,
      flowRoutes.claimOpen.path,
      Effect.gen(function* () {
        yield* open;
        yield* claimOpen;
        yield* principal;
        return accepted();
      }).pipe(respondFlowFailures, respondFailures),
    );

    yield* router.add(
      flowRoutes.claim.method,
      flowRoutes.claim.path,
      Effect.gen(function* () {
        yield* open;
        yield* claimOpen;
        const { userId } = yield* principal;
        const { code } = yield* body(ClaimRequest);
        return yield* respondJson(ClaimResponse)(yield* flows.claim(userId, code));
      }).pipe(respondFlowFailures, respondFailures),
    );

    if (Option.isNone(mock)) return;
    const webhook = mock.value;

    const referenceOfPage = Effect.gen(function* () {
      const request = yield* HttpServerRequest.HttpServerRequest;
      const [text, ...rest] = tailOf(request.url, flowRoutes.mockCheckoutPage);
      const reference = decodeReference(text);
      if (Option.isNone(reference) || rest.length > 0) return yield* new FlowNotFound();
      return reference.value;
    });

    yield* router.add(
      flowRoutes.mockCheckoutPage.method,
      flowRoutes.mockCheckoutPage.path,
      Effect.gen(function* () {
        yield* open;
        const page = yield* flows.checkoutPage(yield* referenceOfPage);
        return respondPage(
          mockPage(page.productId, "Pay starts the plan as a real checkout would."),
        );
      }).pipe(respondFlowFailures),
    );

    yield* router.add(
      flowRoutes.mockCheckoutAction.method,
      flowRoutes.mockCheckoutAction.path,
      Effect.gen(function* () {
        yield* open;
        const reference = yield* referenceOfPage;
        const page = yield* flows.checkoutPage(reference);
        const { outcome } = yield* HttpServerRequest.schemaBodyUrlParams(MockOutcome);
        if (outcome === "cancel")
          return HttpServerResponse.redirect(page.cancelUrl, { status: 303 });
        if (outcome === "fail") {
          return respondPage(
            mockPage(page.productId, "The test payment failed. Nothing was charged; try again."),
          );
        }
        const product = plusProductOf(page.productId);
        if (product === undefined) return yield* fail(FlowApiError.cases.NotFound.make({}), 404);
        const now = yield* Clock.currentTimeMillis;
        const trial = product.trialDays > 0;
        const days = trial ? product.trialDays : product.parcels * MOCK_MONTH_DAYS;
        const delivery = yield* webhook.delivery([
          CheckoutEvent.Paid({
            reference,
            subscription: `mock-${reference}`,
            transactionId: `mock-${reference}-1`,
            purchasedAt: now,
            expiresAt: now + days * DAY_MS,
            trial,
          }),
        ]);
        yield* flows.receiveWebhook(delivery);
        return HttpServerResponse.redirect(page.successUrl, { status: 303 });
      }).pipe(respondFlowFailures),
    );
  }),
).pipe(Layer.orDie);
