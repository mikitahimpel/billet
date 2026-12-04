import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { CountryCode, MediaKind } from "@billet/contracts-domain/list";
import type {
  TitleDetails,
  TitleSearchResponse,
  TitleSummary,
} from "@billet/contracts-http-api/titles";
import type { TitleNotFound, TitlesBusy, TitlesUnavailable } from "./titles-error.ts";

export interface TitleSeed {
  readonly kind: MediaKind;
  readonly tmdb: number;
}

/**
 * Where films and shows come from (docs/titles-source.md). Every source answers the same shapes
 * with the same ids, TMDB's numbers, so app 1.0 and the pair's saved items work with either.
 */
export interface TitleSource {
  readonly search: (
    query: string,
    language: string,
  ) => Effect.Effect<TitleSearchResponse, TitlesBusy | TitlesUnavailable>;
  readonly details: (
    kind: MediaKind,
    tmdb: number,
    country: CountryCode,
    language: string,
  ) => Effect.Effect<TitleDetails, TitleNotFound | TitlesBusy | TitlesUnavailable>;
  /** Round-robin over each seed's list, without repeats or the seeds themselves. */
  readonly recommendations: (
    seeds: ReadonlyArray<TitleSeed>,
    language: string,
  ) => Effect.Effect<TitleSearchResponse, TitlesBusy | TitlesUnavailable>;
}

export type TitleSourceName = "tmdb" | "wikidata";

/** Which source answers a caller: the `titles-free` flag for its pair. Never fails. */
export class TitleSourceChoice extends Context.Service<
  TitleSourceChoice,
  {
    readonly forCaller: (userId: UserId, appVersion: string) => Effect.Effect<TitleSourceName>;
  }
>()("@billet/backend-titles/TitleSourceChoice") {
  static readonly always = (name: TitleSourceName): Layer.Layer<TitleSourceChoice> =>
    Layer.succeed(
      TitleSourceChoice,
      TitleSourceChoice.of({ forCaller: () => Effect.succeed(name) }),
    );
}

export const maxRecommendations = 20;

const keyOf = (title: TitleSeed) => `${title.kind}:${title.tmdb}`;

/** One from each list in turn, skipping the seeds and anything already taken. */
export const interleave = (
  seeds: ReadonlyArray<TitleSeed>,
  lists: ReadonlyArray<ReadonlyArray<TitleSummary>>,
): ReadonlyArray<TitleSummary> => {
  const seen = new Set(seeds.map(keyOf));
  const results: Array<TitleSummary> = [];
  const longest = Math.max(0, ...lists.map((found) => found.length));
  for (let at = 0; at < longest && results.length < maxRecommendations; at += 1) {
    for (const found of lists) {
      const title = found[at];
      if (title === undefined || seen.has(keyOf(title))) continue;
      seen.add(keyOf(title));
      results.push(title);
    }
  }
  return results.slice(0, maxRecommendations);
};
