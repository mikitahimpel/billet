import type { Answers } from "@billet/contracts-flows/answers";
import type { Flow } from "@billet/contracts-flows/flow";
import type { ShortComparison } from "@billet/contracts-flows/report";
import type {
  CheckoutReference,
  ClaimCodeResponse,
  FlowApiError,
  KeepAnswersRequest,
  OpenPartnerLinkResponse,
  PartnerLinkResponse,
  PartnerToken,
  ResultResponse,
  RunKey,
  SendEventsRequest,
  StartCheckoutRequest,
  StartCheckoutResponse,
  StartRunResponse,
} from "@billet/contracts-flows/web-api";
import type { AgeBand } from "@billet/contracts-flows/age";

/**
 * The flow routes as the page calls them. Only types come from the contracts, so the page ships
 * no Effect and no Schema: the Worker checks every request, and its answers are trusted as typed.
 * The paths are `flowRoutes` in `@billet/contracts-flows/web-api`.
 */

/** A refusal by its tag, or `Offline` when no answer came back at all. */
export type QuizFailure = FlowApiError["_tag"] | "Offline";

export type QuizResult<A> =
  | { readonly ok: true; readonly value: A }
  | { readonly ok: false; readonly failure: QuizFailure };

const failureTags: ReadonlySet<string> = new Set<QuizFailure>([
  "NotFound",
  "Invalid",
  "NotAllowed",
  "NotOnSale",
  "NotReady",
  "Taken",
  "Unavailable",
]);

const failureOf = async (response: Response): Promise<QuizFailure> => {
  const body: unknown = await response.json().catch(() => null);
  const tag = typeof body === "object" && body !== null && "_tag" in body ? String(body._tag) : "";
  return failureTags.has(tag) ? (tag as QuizFailure) : "Unavailable";
};

const NO_CONTENT = 204;

export const quizApi = (origin: string) => {
  const call = async <A>(path: string, init: RequestInit): Promise<QuizResult<A>> => {
    try {
      const response = await fetch(`${origin}${path}`, init);
      if (!response.ok) return { ok: false, failure: await failureOf(response) };
      const value =
        response.status === NO_CONTENT ? undefined : ((await response.json()) as unknown);
      return { ok: true, value: value as A };
    } catch {
      return { ok: false, failure: "Offline" };
    }
  };

  const post = <A>(path: string, body: unknown, keepalive = false) =>
    call<A>(path, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
      // A flush on pagehide must outlive the page.
      keepalive,
    });

  return {
    startRun: (slug: string) => post<StartRunResponse>("/v1/flows/runs", { slug }),
    version: (slug: string, version: number) =>
      call<Flow>(`/v1/flows/versions/${encodeURIComponent(slug)}/${version}`, { method: "GET" }),
    sendEvents: (request: SendEventsRequest, keepalive: boolean) =>
      post<void>("/v1/flows/events", request, keepalive),
    keepAnswers: (request: KeepAnswersRequest) => post<void>("/v1/flows/answers", request),
    compare: (partner: PartnerToken, age: AgeBand, answers: Answers) =>
      post<ShortComparison>("/v1/flows/compare", { partner, age, answers }),
    makePartnerLink: (run: string) => post<PartnerLinkResponse>("/v1/flows/partner-links", { run }),
    openPartnerLink: (token: string) =>
      post<OpenPartnerLinkResponse>("/v1/flows/partner", { token }),
    result: (key: RunKey) => post<ResultResponse>("/v1/flows/result", key),
    deleteAnswers: (key: RunKey) => post<void>("/v1/flows/answers/delete", key),
    startCheckout: (request: StartCheckoutRequest) =>
      post<StartCheckoutResponse>("/v1/flows/checkout", request),
    claimCode: (reference: CheckoutReference) =>
      post<ClaimCodeResponse>("/v1/flows/checkout/code", { reference }),
  };
};

export type QuizApi = ReturnType<typeof quizApi>;
