import { Clock, Context, Effect, Layer, Option, Schema } from "effect";
import { Digest, SecureRandom } from "effect/crypto";
import { inviteCodeAlphabet, type UserId } from "@billet/contracts-domain/ids";
import { plusProductFor, plusProductOf } from "@billet/contracts-domain/plus";
import { type AgeBand } from "@billet/contracts-flows/age";
import type { Answers } from "@billet/contracts-flows/answers";
import { type Flow, type FlowSlug, type StepId } from "@billet/contracts-flows/flow";
import { offerById } from "@billet/contracts-flows/offers";
import { pairReport, type ShortComparison, shortComparison } from "@billet/contracts-flows/report";
import { answerFits } from "@billet/contracts-flows/scoring";
import {
  CheckoutReference,
  ClaimCode,
  type ClaimCodeResponse,
  type ClaimResponse,
  type KeepAnswersRequest,
  type OpenPartnerLinkResponse,
  PartnerToken,
  type PartnerLinkResponse,
  type ResultResponse,
  type RunKey,
  RunToken,
  type SendEventsRequest,
  type StartCheckoutRequest,
  type StartCheckoutResponse,
  type StartRunResponse,
  type StepEvent,
} from "@billet/contracts-flows/web-api";
import {
  type BadSignature,
  type CheckoutEvent,
  CheckoutProvider,
  type WebhookDelivery,
} from "./checkout-provider.ts";
import {
  type CheckoutStatus,
  FlowRunStore,
  type KeepingAgeBand,
  type StoredCheckout,
  type StoredRun,
  type WebPeriod,
} from "./flow-run-store.ts";
import { FlowStore } from "./flow-store.ts";
import { FlowsConfig } from "./flows-config.ts";
import {
  FlowInvalid,
  FlowNotAllowed,
  FlowNotFound,
  FlowNotOnSale,
  FlowNotReady,
  type FlowsUnavailable,
  FlowTaken,
} from "./flows-error.ts";
import { RunEventGate } from "./run-event-gate.ts";
import { eventProblem, incrementsOf } from "./step-counts.ts";
import { WebPlus, type WebSubscription } from "./web-plus.ts";
import { ageAccess } from "@billet/contracts-flows/age-rules";
import { isQuestion } from "@billet/contracts-flows/steps";
import { readBack } from "@billet/contracts-flows/read-back";
import { type LiveVariant } from "@billet/contracts-flows/live-variants";

const DAY_MS = 86_400_000;
/** Kept answers, partner links and claim codes live 30 days (docs/web-flows.md#where-the-answers-live-gdpr). */
const KEPT_DAYS = 30;
const RUN_TOKEN_BYTES = 16;
const CLAIM_CODE_LENGTH = 10;

const encoder = new TextEncoder();
const hex = (bytes: Uint8Array) =>
  Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
const decodeRunToken = Schema.decodeSync(RunToken);
const decodePartnerToken = Schema.decodeSync(PartnerToken);
const decodeReference = Schema.decodeSync(CheckoutReference);
const decodeClaimCode = Schema.decodeSync(ClaimCode);

const utcDay = (millis: number) => new Date(millis).toISOString().slice(0, 10);

/** The landing's pages a checkout leads back to (docs/web-flows.md#how-a-web-buyer-gets-plus-in-the-app). */
const successUrlOf = (siteOrigin: string, slug: string, reference: CheckoutReference) =>
  `${siteOrigin}/quiz/${slug}/done/?ref=${reference}`;
const backUrlOf = (siteOrigin: string, slug: string) => `${siteOrigin}/quiz/${slug}/`;

/** The version a new run gets: a roll in [0, 1) walks the weights in order. */
export const drawVersion = (live: ReadonlyArray<LiveVariant>, roll: number): number => {
  const total = live.reduce((sum, { weight }) => sum + weight, 0);
  let left = roll * total;
  for (const variant of live) {
    left -= variant.weight;
    if (left < 0) return variant.version;
  }
  return live[live.length - 1]?.version ?? 0;
};

const keepingBand = (band: AgeBand): KeepingAgeBand | undefined =>
  band === "16-17" || band === "18+" ? band : undefined;

/** Why the answers cannot belong to the flow, or undefined when each fits its question. */
const answersProblem = (flow: Flow, answers: Answers): string | undefined => {
  const questions = new Map(flow.steps.filter(isQuestion).map((step) => [step.id, step]));
  for (const [id, answer] of Object.entries(answers)) {
    const step = questions.get(id as StepId);
    if (step === undefined) return `${id} is not a question of this flow`;
    if (!answerFits(step, answer)) return `the answer to ${id} does not fit the question`;
  }
  return undefined;
};

const upsertPeriod = (periods: ReadonlyArray<WebPeriod>, period: WebPeriod) => [
  ...periods.filter(({ transactionId }) => transactionId !== period.transactionId),
  period,
];

type Failure = FlowsUnavailable | FlowNotFound | FlowInvalid | FlowNotAllowed;

export class FlowsService extends Context.Service<
  FlowsService,
  {
    readonly startRun: (slug: FlowSlug) => Effect.Effect<StartRunResponse, Failure>;
    /** A published version only: a draft or an unknown version is not found. */
    readonly publishedVersion: (slug: FlowSlug, version: number) => Effect.Effect<Flow, Failure>;
    readonly sendEvents: (request: SendEventsRequest) => Effect.Effect<void, Failure>;
    readonly keepAnswers: (request: KeepAnswersRequest) => Effect.Effect<void, Failure>;
    readonly compare: (
      partner: PartnerToken,
      age: AgeBand,
      answers: Answers,
    ) => Effect.Effect<ShortComparison, Failure | FlowNotReady>;
    readonly makePartnerLink: (run: RunToken) => Effect.Effect<PartnerLinkResponse, Failure>;
    readonly openPartnerLink: (
      token: PartnerToken,
    ) => Effect.Effect<OpenPartnerLinkResponse, Failure>;
    readonly result: (key: RunKey) => Effect.Effect<ResultResponse, Failure>;
    readonly deleteAnswers: (key: RunKey) => Effect.Effect<void, FlowsUnavailable>;
    readonly startCheckout: (
      request: StartCheckoutRequest,
    ) => Effect.Effect<StartCheckoutResponse, Failure | FlowNotOnSale>;
    readonly claimCode: (
      reference: CheckoutReference,
    ) => Effect.Effect<ClaimCodeResponse, Failure | FlowNotReady>;
    readonly receiveWebhook: (
      delivery: WebhookDelivery,
    ) => Effect.Effect<void, FlowsUnavailable | BadSignature>;
    readonly claim: (
      userId: UserId,
      code: ClaimCode,
    ) => Effect.Effect<ClaimResponse, Failure | FlowNotReady | FlowTaken>;
    /** What the mock page shows for a checkout, and where its buttons lead. */
    readonly checkoutPage: (reference: CheckoutReference) => Effect.Effect<
      {
        readonly productId: string;
        readonly status: CheckoutStatus;
        readonly successUrl: string;
        readonly cancelUrl: string;
      },
      FlowsUnavailable | FlowNotFound
    >;
  }
>()("@billet/backend-flows/FlowsService") {
  static readonly layer: Layer.Layer<
    FlowsService,
    never,
    | FlowStore
    | FlowRunStore
    | CheckoutProvider
    | RunEventGate
    | WebPlus
    | FlowsConfig
    | Digest.Digest
    | SecureRandom.SecureRandom
  > = Layer.effect(
    FlowsService,
    Effect.gen(function* () {
      const flows = yield* FlowStore;
      const runs = yield* FlowRunStore;
      const provider = yield* CheckoutProvider;
      const gate = yield* RunEventGate;
      const plus = yield* WebPlus;
      const { siteOrigin } = yield* FlowsConfig;
      const digest = yield* Digest.Digest;
      const random = yield* SecureRandom.SecureRandom;

      const hashOf = (text: string) =>
        digest.digestHex(Digest.sha256, encoder.encode(text)).pipe(Effect.orDie);
      const randomHex = random.randomBytes(RUN_TOKEN_BYTES).pipe(Effect.map(hex), Effect.orDie);
      // The alphabet has 32 symbols, so masking a random byte to 5 bits picks one without bias.
      const newClaimCode = random.randomBytes(CLAIM_CODE_LENGTH).pipe(
        Effect.map((bytes) =>
          decodeClaimCode(Array.from(bytes, (byte) => inviteCodeAlphabet[byte & 31]).join("")),
        ),
        Effect.orDie,
      );

      const publishedVersion = Effect.fn("FlowsService.publishedVersion")(function* (
        slug: FlowSlug,
        version: number,
      ) {
        const stored = yield* flows.version(slug, version);
        if (Option.isNone(stored) || stored.value.status !== "published") {
          return yield* new FlowNotFound();
        }
        return stored.value.definition;
      });

      const refuseUnless = (allowed: boolean) =>
        allowed ? Effect.void : Effect.fail(new FlowNotAllowed());

      const checkedAnswers = (flow: Flow, answers: Answers) => {
        const problem = answersProblem(flow, answers);
        return problem === undefined
          ? Effect.void
          : Effect.fail(new FlowInvalid({ message: problem }));
      };

      const keptRun = (runHash: string, now: number) =>
        runs.run(runHash, now).pipe(
          Effect.flatMap(
            Option.match({
              onNone: () => Effect.fail(new FlowNotFound()),
              onSome: Effect.succeed,
            }),
          ),
        );

      const linkOf = (token: PartnerToken, now: number) =>
        Effect.gen(function* () {
          const link = yield* runs.link(yield* hashOf(token), now);
          if (Option.isNone(link)) return yield* new FlowNotFound();
          return link.value;
        });

      const countServerEvent = (checkout: StoredCheckout, event: StepEvent, now: number) =>
        runs.countSteps([
          {
            flow: checkout.flow,
            version: checkout.version,
            step: checkout.step,
            key: event,
            day: utcDay(now),
            count: 1,
          },
        ]);

      const runHashOf = (key: RunKey) =>
        Effect.gen(function* () {
          if ("run" in key) return Option.some(yield* hashOf(key.run));
          const checkout = yield* runs.checkout(yield* hashOf(key.reference));
          return Option.map(checkout, ({ runHash }) => runHash);
        });

      const subscriptionOf = (
        checkout: StoredCheckout,
        subscriptionId: string,
      ): WebSubscription => ({
        subscriptionId,
        productId: checkout.productId,
        environment: checkout.provider,
        expiresAt: checkout.expiresAt ?? checkout.updatedAt,
        autoRenew: checkout.autoRenew,
        periods: checkout.periods,
      });

      const startRun = Effect.fn("FlowsService.startRun")(function* (slug: FlowSlug) {
        const summary = yield* flows.find(slug);
        if (Option.isNone(summary) || summary.value.live === null) {
          return yield* new FlowNotFound();
        }
        const roll = yield* random.randomBytes(4).pipe(
          Effect.map((bytes) => new DataView(bytes.buffer).getUint32(0) / 2 ** 32),
          Effect.orDie,
        );
        return {
          run: decodeRunToken(yield* randomHex),
          version: drawVersion(summary.value.live, roll),
        };
      });

      const sendEvents = Effect.fn("FlowsService.sendEvents")(function* (
        request: SendEventsRequest,
      ) {
        yield* refuseUnless(ageAccess(request.age).keepsAnswers);
        const flow = yield* publishedVersion(request.slug, request.version);
        const steps = new Map(flow.steps.map((step) => [step.id, step]));
        for (const event of request.events) {
          const step = steps.get(event.step);
          const problem =
            step === undefined ? `${event.step} is not a step` : eventProblem(step, event);
          if (problem !== undefined) return yield* new FlowInvalid({ message: problem });
        }
        const firstTimes = yield* Effect.forEach(request.events, (event) =>
          Effect.flatMap(
            hashOf(`${request.run}:${request.version}:${event.step}:${event.event}`),
            gate.first,
          ),
        );
        const fresh = request.events.filter((_, index) => firstTimes[index] === true);
        if (fresh.length === 0) return;
        const now = yield* Clock.currentTimeMillis;
        const { steps: stepIncrements, options } = incrementsOf(
          flow,
          request.version,
          utcDay(now),
          fresh,
        );
        yield* runs.countSteps(stepIncrements);
        if (options.length > 0) yield* runs.countOptions(options);
      });

      const keepAnswers = Effect.fn("FlowsService.keepAnswers")(function* (
        request: KeepAnswersRequest,
      ) {
        const band = keepingBand(request.age);
        if (band === undefined) return yield* new FlowNotAllowed();
        const flow = yield* publishedVersion(request.slug, request.version);
        yield* checkedAnswers(flow, request.answers);
        const now = yield* Clock.currentTimeMillis;
        const partner = request.partner;
        const firstRunHash =
          partner === undefined
            ? null
            : yield* Effect.gen(function* () {
                yield* refuseUnless(ageAccess(request.age).compares);
                const link = yield* linkOf(partner, now);
                if (link.flow !== request.slug || link.version !== request.version) {
                  return yield* new FlowInvalid({ message: "the link is for another version" });
                }
                return link.runHash;
              });
        const run: StoredRun = {
          runHash: yield* hashOf(request.run),
          flow: request.slug,
          version: request.version,
          role: firstRunHash === null ? "first" : "partner",
          firstRunHash,
          ageBand: band,
          answers: request.answers,
          createdAt: now,
          expiresAt: now + KEPT_DAYS * DAY_MS,
        };
        yield* runs.saveRun(run);
        yield* runs.purge(now);
      });

      const compare = Effect.fn("FlowsService.compare")(function* (
        partner: PartnerToken,
        age: AgeBand,
        answers: Answers,
      ) {
        yield* refuseUnless(ageAccess(age).compares);
        const now = yield* Clock.currentTimeMillis;
        const link = yield* linkOf(partner, now);
        const first = yield* runs.run(link.runHash, now);
        if (Option.isNone(first)) return yield* new FlowNotReady();
        const flow = yield* publishedVersion(link.flow as FlowSlug, link.version);
        yield* checkedAnswers(flow, answers);
        return shortComparison(flow, first.value.answers, answers);
      });

      const makePartnerLink = Effect.fn("FlowsService.makePartnerLink")(function* (
        token: RunToken,
      ) {
        const now = yield* Clock.currentTimeMillis;
        const run = yield* keptRun(yield* hashOf(token), now);
        if (run.role !== "first") return yield* new FlowNotAllowed();
        const partner = decodePartnerToken(yield* randomHex);
        const expiresAt = now + KEPT_DAYS * DAY_MS;
        yield* runs.saveLink({
          tokenHash: yield* hashOf(partner),
          runHash: run.runHash,
          flow: run.flow,
          version: run.version,
          createdAt: now,
          expiresAt,
        });
        return { token: partner, expiresAt };
      });

      const openPartnerLink = Effect.fn("FlowsService.openPartnerLink")(function* (
        token: PartnerToken,
      ) {
        const link = yield* linkOf(token, yield* Clock.currentTimeMillis);
        return { slug: link.flow as FlowSlug, version: link.version };
      });

      const result = Effect.fn("FlowsService.result")(function* (key: RunKey) {
        const now = yield* Clock.currentTimeMillis;
        const runHash = yield* runHashOf(key);
        if (Option.isNone(runHash)) return yield* new FlowNotFound();
        const run = yield* keptRun(runHash.value, now);
        const flow = yield* publishedVersion(run.flow as FlowSlug, run.version);
        const other =
          run.firstRunHash === null
            ? yield* runs.partnerRunOf(run.runHash, now)
            : yield* runs.run(run.firstRunHash, now);
        const comparison = Option.map(other, (them) =>
          run.role === "first"
            ? shortComparison(flow, run.answers, them.answers)
            : shortComparison(flow, them.answers, run.answers),
        );
        const paid =
          run.role === "first" &&
          (yield* runs.checkoutsOfRun(run.runHash)).some(({ status }) => status !== "started");
        const report =
          paid && Option.isSome(other) ? pairReport(flow, run.answers, other.value.answers) : null;
        return {
          readBack: readBack(flow, run.answers),
          comparison: Option.getOrNull(comparison),
          report,
        };
      });

      const deleteAnswers = Effect.fn("FlowsService.deleteAnswers")(function* (key: RunKey) {
        const runHash = yield* runHashOf(key);
        if (Option.isSome(runHash)) yield* runs.deleteRun(runHash.value);
      });

      const startCheckout = Effect.fn("FlowsService.startCheckout")(function* (
        request: StartCheckoutRequest,
      ) {
        yield* refuseUnless(ageAccess(request.age).pays);
        const flow = yield* publishedVersion(request.slug, request.version);
        const paywall = flow.steps.find((step) => step.id === request.step);
        if (paywall?._tag !== "Paywall") {
          return yield* new FlowInvalid({ message: `${request.step} is not a paywall` });
        }
        const product = plusProductFor(request.plan);
        const offer = offerById[paywall.offer];
        if (!offer.plans.some(({ id }) => id === product.id)) {
          return yield* new FlowInvalid({
            message: `${paywall.offer} has no ${request.plan} plan`,
          });
        }
        const now = yield* Clock.currentTimeMillis;
        const reference = decodeReference(yield* randomHex);
        const checkout: StoredCheckout = {
          referenceHash: yield* hashOf(reference),
          flow: request.slug,
          version: request.version,
          step: paywall.id,
          runHash: yield* hashOf(request.run),
          offer: paywall.offer,
          productId: product.id,
          adult: true,
          provider: provider.name,
          status: "started",
          subscriptionId: null,
          periods: [],
          autoRenew: false,
          expiresAt: null,
          userId: null,
          claimedAt: null,
          createdAt: now,
          updatedAt: now,
        };
        const { url } = yield* provider
          .start({
            offer: paywall.offer,
            product,
            reference,
            adult: true,
            successUrl: successUrlOf(siteOrigin, request.slug, reference),
            cancelUrl: backUrlOf(siteOrigin, request.slug),
          })
          .pipe(Effect.catchTag("CheckoutUnavailable", () => Effect.fail(new FlowNotOnSale())));
        yield* runs.saveCheckout(checkout);
        yield* countServerEvent(checkout, "checkout-started", now);
        return { reference, url };
      });

      const claimCode = Effect.fn("FlowsService.claimCode")(function* (
        reference: CheckoutReference,
      ) {
        const checkout = yield* runs.checkout(yield* hashOf(reference));
        if (Option.isNone(checkout)) return yield* new FlowNotFound();
        if (checkout.value.status !== "paid" || checkout.value.userId !== null) {
          return yield* new FlowNotReady();
        }
        const now = yield* Clock.currentTimeMillis;
        const code = yield* newClaimCode;
        const expiresAt = now + KEPT_DAYS * DAY_MS;
        yield* runs.saveClaimCode({
          codeHash: yield* hashOf(code),
          referenceHash: checkout.value.referenceHash,
          createdAt: now,
          expiresAt,
        });
        yield* runs.purge(now);
        return { code, expiresAt };
      });

      const applied = (checkout: StoredCheckout, event: CheckoutEvent, now: number) => {
        const changed = { ...checkout, updatedAt: now };
        switch (event._tag) {
          case "Paid":
            return {
              ...changed,
              status: "paid" as const,
              subscriptionId: event.subscription,
              periods: upsertPeriod(checkout.periods, {
                transactionId: event.transactionId,
                purchasedAt: event.purchasedAt,
                expiresAt: event.expiresAt,
                trial: event.trial,
                revokedAt: null,
              }),
              autoRenew: true,
              expiresAt: event.expiresAt,
            };
          case "Renewed":
            return {
              ...changed,
              periods: upsertPeriod(checkout.periods, {
                transactionId: event.transactionId,
                purchasedAt: event.purchasedAt,
                expiresAt: event.expiresAt,
                trial: false,
                revokedAt: null,
              }),
              autoRenew: true,
              expiresAt: Math.max(checkout.expiresAt ?? 0, event.expiresAt),
            };
          case "Cancelled":
            return { ...changed, autoRenew: false };
          case "Refunded":
            return {
              ...changed,
              periods: checkout.periods.map((period) =>
                period.transactionId === event.transactionId && period.revokedAt === null
                  ? { ...period, revokedAt: now }
                  : period,
              ),
            };
          case "Ended":
            return {
              ...changed,
              status: "ended" as const,
              autoRenew: false,
              expiresAt: Math.min(checkout.expiresAt ?? event.at, event.at),
            };
        }
      };

      const applyEvent = Effect.fn("FlowsService.applyEvent")(function* (event: CheckoutEvent) {
        const found = yield* runs.checkout(yield* hashOf(event.reference));
        if (Option.isNone(found)) {
          yield* Effect.logWarning("flow checkout event for an unknown checkout", event._tag);
          return;
        }
        const checkout = found.value;
        // Only a payment opens a checkout; anything else before it is out of order and dropped.
        if (checkout.status === "started" && event._tag !== "Paid") return;
        const now = yield* Clock.currentTimeMillis;
        const next = applied(checkout, event, now);
        yield* runs.saveCheckout(next);
        if (event._tag === "Paid" && checkout.status === "started") {
          yield* countServerEvent(checkout, "paid", now);
        }
        if (next.userId === null || next.subscriptionId === null) return;
        yield* plus.bind(next.userId as UserId, subscriptionOf(next, next.subscriptionId));
        if (event._tag === "Refunded") yield* plus.refund(event.transactionId);
      });

      const receiveWebhook = Effect.fn("FlowsService.receiveWebhook")(function* (
        delivery: WebhookDelivery,
      ) {
        const events = yield* provider.parseWebhook(delivery);
        for (const event of events) yield* applyEvent(event);
      });

      const claim = Effect.fn("FlowsService.claim")(function* (userId: UserId, code: ClaimCode) {
        yield* refuseUnless(yield* plus.mayClaim(userId));
        const now = yield* Clock.currentTimeMillis;
        const codeHash = yield* hashOf(code);
        const stored = yield* runs.claimCode(codeHash, now);
        if (Option.isNone(stored)) return yield* new FlowNotFound();
        const found = yield* runs.checkout(stored.value.referenceHash);
        if (Option.isNone(found)) return yield* new FlowNotFound();
        const checkout = found.value;
        const product = plusProductOf(checkout.productId);
        if (checkout.subscriptionId === null || product === undefined) {
          return yield* new FlowNotReady();
        }
        if (checkout.userId !== null && checkout.userId !== userId) return yield* new FlowTaken();
        const bound = yield* plus.bind(userId, subscriptionOf(checkout, checkout.subscriptionId));
        if (bound === "taken") return yield* new FlowTaken();
        if (checkout.userId === null) {
          yield* runs.saveCheckout({ ...checkout, userId, claimedAt: now, updatedAt: now });
          yield* countServerEvent(checkout, "app-claimed", now);
        }
        yield* runs.deleteClaimCode(codeHash);
        return { productId: product.id, expiresAt: checkout.expiresAt ?? now };
      });

      const checkoutPage = Effect.fn("FlowsService.checkoutPage")(function* (
        reference: CheckoutReference,
      ) {
        const found = yield* runs.checkout(yield* hashOf(reference));
        if (Option.isNone(found)) return yield* new FlowNotFound();
        const { flow, productId, status } = found.value;
        return {
          productId,
          status,
          successUrl: successUrlOf(siteOrigin, flow, reference),
          cancelUrl: backUrlOf(siteOrigin, flow),
        };
      });

      return FlowsService.of({
        startRun,
        publishedVersion,
        sendEvents,
        keepAnswers,
        compare,
        makePartnerLink,
        openPartnerLink,
        result,
        deleteAnswers,
        startCheckout,
        claimCode,
        receiveWebhook,
        claim,
        checkoutPage,
      });
    }),
  );
}
