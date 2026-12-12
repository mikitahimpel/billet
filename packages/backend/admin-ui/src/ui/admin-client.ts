import { Context, Effect, Layer } from "effect";
import { HttpClient, HttpClientRequest } from "effect/http";
import { HttpApiClient } from "effect/http-api";
import { AdminPanelApi } from "@billet/contracts-admin-api/admin-panel-api";
import { AdminReadApi, panelApiPrefix } from "@billet/contracts-admin-api/admin-read-api";
import { AdminApiError } from "./admin-http.ts";

/** Typed clients for the Worker's two admin APIs, both under `/admin/api` on `origin`. */
export class AdminClient extends Context.Service<
  AdminClient,
  {
    readonly read: HttpApiClient.ForApi<typeof AdminReadApi>;
    readonly panel: HttpApiClient.ForApi<typeof AdminPanelApi>;
  }
>()("admin/AdminClient") {
  static readonly layerAt = (origin: string) =>
    Layer.effect(
      AdminClient,
      Effect.gen(function* () {
        const transformClient = HttpClient.mapRequest(
          HttpClientRequest.prependUrl(`${origin}${panelApiPrefix}`),
        );
        return {
          read: yield* HttpApiClient.make(AdminReadApi, { transformClient }),
          panel: yield* HttpApiClient.make(AdminPanelApi, { transformClient }),
        };
      }),
    );
}

const NO_ANSWER = 0;
const UNDECODABLE = 200;

const statusByTag: Readonly<Record<string, number>> = {
  Refused: 400,
  FlowHasProblems: 400,
  NotFound: 404,
  Conflict: 409,
  Exists: 409,
  TooLarge: 413,
  Unavailable: 503,
  SchemaError: UNDECODABLE,
};

const responseStatusOf = (error: object): number | undefined => {
  if (!("reason" in error) || typeof error.reason !== "object" || error.reason === null) {
    return undefined;
  }
  const { reason } = error;
  if (!("response" in reason) || typeof reason.response !== "object") return undefined;
  const response = reason.response as { readonly status?: unknown } | null;
  return typeof response?.status === "number" ? response.status : undefined;
};

/**
 * The HTTP status a failed call stands for: the contract error's, the response's, 200 for an
 * answer that doesn't decode, 0 when nothing answered.
 */
export const statusOf = (error: unknown): number => {
  if (typeof error !== "object" || error === null) return NO_ANSWER;
  const tag = "_tag" in error ? String(error._tag) : "";
  return statusByTag[tag] ?? responseStatusOf(error) ?? NO_ANSWER;
};

/** For a query: every failure is "couldn't load" with its status; the page never shows a body. */
export const asAdminApiError = <A, E, R>(effect: Effect.Effect<A, E, R>) =>
  Effect.mapError(effect, (error) => new AdminApiError({ status: statusOf(error) }));

const refusingTags: ReadonlyArray<string> = ["Refused", "TooLarge", "SchemaError"];

/**
 * Why a write was refused, in words for the form: the Worker's `Refused` or `TooLarge`, or the
 * contract's own reason when the client wouldn't send the request at all (`SchemaError`).
 */
export const refusalOf = (error: unknown): string | undefined => {
  if (typeof error !== "object" || error === null || !("_tag" in error)) return undefined;
  if (!refusingTags.includes(String(error._tag))) return undefined;
  return "message" in error && typeof error.message === "string" ? error.message : undefined;
};
