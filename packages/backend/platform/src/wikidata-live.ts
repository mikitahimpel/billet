import { Effect, Layer } from "effect";
import { TitlesBusy, TitlesUnavailable } from "@billet/backend-titles/titles-error";
import { Wikidata } from "@billet/backend-titles/wikidata";
import { spanMethods } from "@billet/backend-observability/span-methods";

const endpoint = "https://www.wikidata.org/w/api.php";

/**
 * Wikimedia answers a generic or missing User-Agent with 403 and wants a name, a version and a
 * contact. It names the product and its public site only: no account, pair or person.
 */
export const userAgent = "OurioTitles/1.0 (https://ourio.mikitahimpel.com/; title lookups) bot";

/** Wikimedia asks a client to wait at least this long after a 429 that names no time. */
const defaultRetrySeconds = 5;
const maxRetrySeconds = 3600;

const retryAfterOf = (header: string | null): number => {
  const seconds = Number(header ?? Number.NaN);
  return Number.isFinite(seconds)
    ? Math.min(maxRetrySeconds, Math.max(1, Math.ceil(seconds)))
    : defaultRetrySeconds;
};

/** No failure body is kept: it may quote the request. */
export const WikidataLive = (fetcher: typeof fetch = fetch): Layer.Layer<Wikidata> =>
  Layer.succeed(
    Wikidata,
    Wikidata.of(
      spanMethods("Wikidata", {
        get: (params) =>
          Effect.gen(function* () {
            const query = new URLSearchParams({ ...params, format: "json" });
            const response = yield* Effect.tryPromise({
              try: () =>
                fetcher(`${endpoint}?${query.toString()}`, {
                  headers: { "user-agent": userAgent, accept: "application/json" },
                }),
              catch: () => new TitlesUnavailable({ reason: "wikidata-unreachable" }),
            });
            if (response.status === 429) {
              return yield* new TitlesBusy({
                retryAfterSeconds: retryAfterOf(response.headers.get("retry-after")),
              });
            }
            if (!response.ok) {
              return yield* new TitlesUnavailable({
                reason: `wikidata-status-${response.status}`,
              });
            }
            return yield* Effect.tryPromise({
              try: () => response.text(),
              catch: () => new TitlesUnavailable({ reason: "wikidata-unreachable" }),
            });
          }),
      }),
    ),
  );
