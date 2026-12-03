import { PlusPlan, PlusProductId } from "@billet/contracts-domain/plus";
import { Schema } from "effect";
import { AgeBand } from "./age.ts";
import { Answers } from "./answers.ts";
import { FlowSlug, StepId } from "./flow.ts";
import { PairReport, ReadBackAnswer, ShortComparison } from "./report.ts";

/**
 * The API a web flow talks to (docs/web-flows.md). Tokens and codes travel in bodies, never in a
 * path, so no log line or route label can hold one. Every route answers 404 while the `web-flows`
 * flag is off.
 */
export const flowRoutes = {
  /** Draws a published version by weight and hands out the run's token. */
  startRun: { method: "POST", path: "/v1/flows/runs" },
  /** `/v1/flows/versions/<slug>/<version>`: a published version, which never changes. */
  getVersion: { method: "GET", path: "/v1/flows/versions/*" },
  sendEvents: { method: "POST", path: "/v1/flows/events" },
  /** Keeps the run's answers: calling it is the consent tick on the result step. */
  keepAnswers: { method: "POST", path: "/v1/flows/answers" },
  /** The free count on the partner's page; nothing is stored. */
  compare: { method: "POST", path: "/v1/flows/compare" },
  makePartnerLink: { method: "POST", path: "/v1/flows/partner-links" },
  openPartnerLink: { method: "POST", path: "/v1/flows/partner" },
  getResult: { method: "POST", path: "/v1/flows/result" },
  deleteAnswers: { method: "POST", path: "/v1/flows/answers/delete" },
  startCheckout: { method: "POST", path: "/v1/flows/checkout" },
  /** A new claim code for a paid checkout; every earlier one stops working. */
  claimCode: { method: "POST", path: "/v1/flows/checkout/code" },
  webhook: { method: "POST", path: "/v1/flows/webhook" },
  /** The app, signed in: 204 while the app may offer a claim code, 404 otherwise. */
  claimOpen: { method: "GET", path: "/v1/flows/claim" },
  /** The app, signed in: binds a web subscription to the caller's account. */
  claim: { method: "POST", path: "/v1/flows/claim" },
  /** Dev stage only: the mock provider's hosted page and its buttons. */
  mockCheckoutPage: { method: "GET", path: "/v1/flows/mock-checkout/*" },
  mockCheckoutAction: { method: "POST", path: "/v1/flows/mock-checkout/*" },
} as const;

/** 128 random bits as 32 hex digits. Held in the page's memory only; only its hash is stored. */
export const RunToken = Schema.String.check(Schema.isPattern(/^[0-9a-f]{32}$/)).pipe(
  Schema.brand("FlowRunToken"),
);
export type RunToken = typeof RunToken.Type;

export const PartnerToken = Schema.String.check(Schema.isPattern(/^[0-9a-f]{32}$/)).pipe(
  Schema.brand("FlowPartnerToken"),
);
export type PartnerToken = typeof PartnerToken.Type;

/** Our opaque checkout id, the only thing the provider carries back to us. */
export const CheckoutReference = Schema.String.check(Schema.isPattern(/^[0-9a-f]{32}$/)).pipe(
  Schema.brand("FlowCheckoutReference"),
);
export type CheckoutReference = typeof CheckoutReference.Type;

/** Ten symbols of the invite alphabet, as invite codes are. */
export const ClaimCode = Schema.String.check(Schema.isPattern(/^[2-9A-HJ-NP-Z]{10}$/)).pipe(
  Schema.brand("FlowClaimCode"),
);
export type ClaimCode = typeof ClaimCode.Type;

export const FlowVersion = Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: 100_000 }));

export const StartRunRequest = Schema.Struct({ slug: FlowSlug });
export const StartRunResponse = Schema.Struct({ run: RunToken, version: FlowVersion });
export type StartRunResponse = typeof StartRunResponse.Type;

/**
 * What the browser may count. `checkout-started`, `paid` and `app-claimed` are counted by the
 * server where they happen, so a page cannot send them.
 */
export const ClientStepEvent = Schema.Literals([
  "viewed",
  "answered",
  "left",
  "continued",
  "skipped",
]);
export type ClientStepEvent = typeof ClientStepEvent.Type;

export const StepEvent = Schema.Literals([
  ...ClientStepEvent.literals,
  "checkout-started",
  "paid",
  "app-claimed",
]);
export type StepEvent = typeof StepEvent.Type;

const MAX_EVENTS = 200;

/** The run's whereabouts, sent with every call that touches it. */
const runOf = {
  run: RunToken,
  slug: FlowSlug,
  version: FlowVersion,
  age: AgeBand,
};

/**
 * Sent only once the age question is answered, and only for 16 and over; the server refuses
 * anything younger. `options` on `answered`: the option ids chosen, or a scale's point as text.
 */
export const SendEventsRequest = Schema.Struct({
  ...runOf,
  events: Schema.Array(
    Schema.Struct({
      step: StepId,
      event: ClientStepEvent,
      options: Schema.optionalKey(
        Schema.Array(Schema.String.check(Schema.isPattern(/^[a-z0-9-]{1,40}$/))).check(
          Schema.isMaxLength(20),
        ),
      ),
    }),
  ).check(Schema.isMinLength(1), Schema.isMaxLength(MAX_EVENTS)),
});
export type SendEventsRequest = typeof SendEventsRequest.Type;

/** `partner`: the link this person came through, which ties their answers to the first run. */
export const KeepAnswersRequest = Schema.Struct({
  ...runOf,
  answers: Answers,
  partner: Schema.optionalKey(PartnerToken),
});
export type KeepAnswersRequest = typeof KeepAnswersRequest.Type;

export const CompareRequest = Schema.Struct({
  partner: PartnerToken,
  age: AgeBand,
  answers: Answers,
});

export const MakePartnerLinkRequest = Schema.Struct({ run: RunToken });
export const PartnerLinkResponse = Schema.Struct({
  token: PartnerToken,
  expiresAt: Schema.Int,
});
export type PartnerLinkResponse = typeof PartnerLinkResponse.Type;

export const OpenPartnerLinkRequest = Schema.Struct({ token: PartnerToken });
/** The partner answers the version the first person answered, so the questions are the same. */
export const OpenPartnerLinkResponse = Schema.Struct({ slug: FlowSlug, version: FlowVersion });
export type OpenPartnerLinkResponse = typeof OpenPartnerLinkResponse.Type;

/** The run by its token while the page holds it, or by the checkout after the provider's page. */
export const RunKey = Schema.Union([
  Schema.Struct({ run: RunToken }),
  Schema.Struct({ reference: CheckoutReference }),
]);
export type RunKey = typeof RunKey.Type;

/**
 * `readBack`: the kept answers read back. `comparison`: once the partner has kept theirs.
 * `report`: the full pair report, only with a paid checkout for this run.
 */
export const ResultResponse = Schema.Struct({
  readBack: Schema.Array(ReadBackAnswer),
  comparison: Schema.NullOr(ShortComparison),
  report: Schema.NullOr(PairReport),
});
export type ResultResponse = typeof ResultResponse.Type;

/** `adult`: the buyer's own "I am 18 or older" tick at checkout, stored with the checkout. */
export const StartCheckoutRequest = Schema.Struct({
  ...runOf,
  step: StepId,
  plan: PlusPlan,
  adult: Schema.Literal(true),
});
export type StartCheckoutRequest = typeof StartCheckoutRequest.Type;

export const StartCheckoutResponse = Schema.Struct({
  reference: CheckoutReference,
  url: Schema.String,
});
export type StartCheckoutResponse = typeof StartCheckoutResponse.Type;

export const ClaimCodeRequest = Schema.Struct({ reference: CheckoutReference });
export const ClaimCodeResponse = Schema.Struct({ code: ClaimCode, expiresAt: Schema.Int });
export type ClaimCodeResponse = typeof ClaimCodeResponse.Type;

export const ClaimRequest = Schema.Struct({ code: ClaimCode });
export const ClaimResponse = Schema.Struct({ productId: PlusProductId, expiresAt: Schema.Int });
export type ClaimResponse = typeof ClaimResponse.Type;

/** Every refusal of a flow route, by what the page can do about it. */
export const FlowApiError = Schema.TaggedUnion({
  /** The flag is off, or the flow, version, run, link or code is unknown or expired. */
  NotFound: {},
  Invalid: { message: Schema.String },
  /** The age answer does not allow this (docs/web-flows.md#age). */
  NotAllowed: {},
  /** No provider on this stage: the paywall shows "Not on sale yet" and the free path. */
  NotOnSale: {},
  /** The checkout has not been paid, or the code was claimed already. */
  NotReady: {},
  /** The subscription is on another account already. */
  Taken: {},
  Unavailable: {},
});
export type FlowApiError = typeof FlowApiError.Type;
