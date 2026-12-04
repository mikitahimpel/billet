import { Clock, Context, Effect, Layer, Option, Schema, Semaphore } from "effect";
import { type MediaKind, ReleaseYear } from "@billet/contracts-domain/list";
import { TitleDetails, TitleSummary } from "@billet/contracts-http-api/titles";
import { TitleCache } from "./title-cache.ts";
import { interleave, type TitleSeed, type TitleSource } from "./title-source.ts";
import { TitleNotFound, TitlesBusy, TitlesUnavailable } from "./titles-error.ts";
import { Wikidata } from "./wikidata.ts";

const day = 86_400;
// Ids never change and genre names hardly do; an item's facts are edited now and then, and a
// search changes as new items get their TMDB number.
export const idTtlSeconds = 30 * day;
export const missingIdTtlSeconds = day;
export const itemTtlSeconds = 7 * day;
export const labelTtlSeconds = 30 * day;
export const searchTtlSeconds = day;
export const neighboursTtlSeconds = 7 * day;

/** Holds the epoch-millisecond instant before which Wikidata is not asked anything. */
export const pauseKey = "wd:pause";

/** Wikimedia's rate-limit page asks for at most three requests at once. */
const parallelRequests = 3;
/** The most ids `wbgetentities` takes in one call. */
const idsPerCall = 50;
const searchLimit = 20;
/** Suggestions share the seed's first genres; with fewer hits than this, its first genre alone. */
const enoughNeighbours = 5;
const genresShared = 2;
const genresShown = 3;

/** Wikidata's properties for TMDB's numbers: which one an item has says film or show. */
const tmdbProperty: Readonly<Record<MediaKind, string>> = { movie: "P4947", tv: "P4983" };
const publicationDate = "P577";
const startTime = "P580";
const genreProperty = "P136";
const duration = "P2047";
const seasonCount = "P2437";
const titleProperty = "P1476";

/** Duration units Wikidata uses, as minutes per unit. */
const minutesPerUnit: Readonly<Record<string, number>> = {
  "http://www.wikidata.org/entity/Q7727": 1,
  "http://www.wikidata.org/entity/Q25235": 60,
  "http://www.wikidata.org/entity/Q11574": 1 / 60,
};

/** What one item gives in one language chain; this is cached, never the raw item (~60 kB). */
const Item = Schema.Struct({
  movie: Schema.optionalKey(Schema.Number),
  tv: Schema.optionalKey(Schema.Number),
  title: Schema.optionalKey(Schema.String),
  year: Schema.optionalKey(Schema.Number),
  runtime: Schema.optionalKey(Schema.Number),
  seasons: Schema.optionalKey(Schema.Number),
  genres: Schema.Array(Schema.String),
  description: Schema.optionalKey(Schema.String),
  /** How many Wikipedias and sister sites link the item: the popularity searches sort by. */
  links: Schema.optionalKey(Schema.Number),
});
type Item = typeof Item.Type;

const Ids = Schema.Array(Schema.String);

type Failure = TitleNotFound | TitlesBusy | TitlesUnavailable;

/**
 * Films and shows from Wikidata (CC0), found by the TMDB numbers Wikidata states, so the answers
 * keep TMDB's ids and shapes. No posters, ratings or where to watch (docs/titles-source.md).
 * After a 429 nothing is asked until `Retry-After`; cached answers are still served.
 */
export class WikidataCatalog extends Context.Service<WikidataCatalog, TitleSource>()(
  "@billet/backend-titles/WikidataCatalog",
) {
  static readonly layer: Layer.Layer<WikidataCatalog, never, Wikidata | TitleCache> = Layer.effect(
    WikidataCatalog,
    Effect.gen(function* () {
      const wikidata = yield* Wikidata;
      const cache = yield* TitleCache;
      const permits = yield* Semaphore.make(parallelRequests);

      const pauseOn = (now: number) => (error: TitlesBusy | TitlesUnavailable) =>
        error._tag === "TitlesBusy"
          ? cache.put(
              pauseKey,
              String(now + error.retryAfterSeconds * 1000),
              error.retryAfterSeconds,
            )
          : Effect.void;

      const ask = (params: Readonly<Record<string, string>>) =>
        Effect.gen(function* () {
          const now = yield* Clock.currentTimeMillis;
          const until = Option.match(yield* cache.get(pauseKey), {
            onNone: () => 0,
            onSome: Number,
          });
          if (until > now) {
            return yield* new TitlesBusy({ retryAfterSeconds: Math.ceil((until - now) / 1000) });
          }
          const body = yield* wikidata
            .get({ ...params, formatversion: "2" })
            .pipe(permits.withPermits(1), Effect.tapError(pauseOn(now)));
          const json = record(yield* parse(body));
          if (json["error"] !== undefined) {
            return yield* new TitlesUnavailable({ reason: "wikidata-error" });
          }
          return json;
        });

      /** `compute`'s answer under `key`; a cached value that no longer decodes is a miss. */
      const remembered = <A>(
        key: string,
        decode: (body: string) => Option.Option<A>,
        ttlSeconds: (value: A) => number,
        compute: Effect.Effect<A, Failure>,
      ): Effect.Effect<A, Failure> =>
        Effect.gen(function* () {
          const cached = Option.flatMap(yield* cache.get(key), decode);
          if (Option.isSome(cached)) return cached.value;
          const value = yield* compute;
          yield* cache.put(key, JSON.stringify(value), ttlSeconds(value));
          return value;
        });

      const searchIds = (search: string, order?: string) =>
        ask({
          action: "query",
          list: "search",
          srsearch: search,
          srnamespace: "0",
          srlimit: String(searchLimit),
          srprop: "",
          ...(order === undefined ? {} : { srsort: order }),
        }).pipe(
          Effect.map((json) =>
            list(record(json["query"])["search"]).flatMap((hit) => {
              const id = text(record(hit)["title"]);
              return id !== undefined && /^Q[1-9][0-9]*$/.test(id) ? [id] : [];
            }),
          ),
        );

      const idOf = (kind: MediaKind, tmdb: number) =>
        remembered(
          `wd:id:${kind}:${tmdb}`,
          decodeIds,
          (found) => (found.length === 0 ? missingIdTtlSeconds : idTtlSeconds),
          searchIds(`haswbstatement:${tmdbProperty[kind]}=${tmdb}`).pipe(
            Effect.map((found) => found.slice(0, 1)),
          ),
        ).pipe(Effect.map((found) => found[0]));

      /**
       * The items found, by id. An id with no TMDB number, or one Wikidata can't read, is left
       * out, and remembered as such, so a search that keeps matching it doesn't ask again.
       */
      const items = (ids: ReadonlyArray<string>, languages: ReadonlyArray<string>) =>
        Effect.gen(function* () {
          const chain = languages.join("|");
          const keyOf = (id: string) => `wd:item:${chain}:${id}`;
          const known = new Map<string, Item | null>();
          const missing: Array<string> = [];
          for (const id of new Set(ids)) {
            const hit = Option.flatMap(yield* cache.get(keyOf(id)), decodeItem);
            if (Option.isSome(hit)) known.set(id, hit.value);
            else missing.push(id);
          }
          const fetched = yield* Effect.forEach(
            chunks(missing, idsPerCall),
            (batch) =>
              ask({
                action: "wbgetentities",
                ids: batch.join("|"),
                props: "labels|descriptions|claims|sitelinks",
                languages: chain,
                languagefallback: "1",
              }),
            { concurrency: parallelRequests },
          );
          const entities = new Map(
            fetched.flatMap((json) => Object.entries(record(json["entities"]))),
          );
          for (const id of missing) {
            const item = itemOf(record(entities.get(id)), languages) ?? null;
            known.set(id, item);
            yield* cache.put(keyOf(id), JSON.stringify(item), itemTtlSeconds);
          }
          const found = new Map<string, Item>();
          for (const [id, item] of known) {
            if (item !== null) found.set(id, item);
          }
          return found;
        });

      const labels = (ids: ReadonlyArray<string>, languages: ReadonlyArray<string>) =>
        Effect.forEach(
          ids,
          (id) =>
            remembered(
              `wd:label:${languages.join("|")}:${id}`,
              decodeLabel,
              () => labelTtlSeconds,
              ask({
                action: "wbgetentities",
                ids: id,
                props: "labels",
                languages: languages.join("|"),
                languagefallback: "1",
              }).pipe(
                Effect.map(
                  (json) =>
                    labelOf(record(record(record(json["entities"])[id])["labels"]), languages) ??
                    "",
                ),
              ),
            ),
          { concurrency: parallelRequests },
        ).pipe(Effect.map((names) => names.filter((name) => name !== "")));

      /** Popular titles of the seed's kind that share its first genres, most linked first. */
      const neighbours = (seed: TitleSeed, languages: ReadonlyArray<string>) =>
        remembered(
          `wd:neighbours:${seed.kind}:${seed.tmdb}`,
          decodeIds,
          () => neighboursTtlSeconds,
          Effect.gen(function* () {
            const id = yield* idOf(seed.kind, seed.tmdb);
            if (id === undefined) return [];
            const item = (yield* items([id], languages)).get(id);
            const genres = (item?.genres ?? []).slice(0, genresShared);
            if (genres.length === 0) return [];
            const ofKind = `haswbstatement:${tmdbProperty[seed.kind]}`;
            const query = (shared: ReadonlyArray<string>) =>
              [...shared.map((genre) => `haswbstatement:${genreProperty}=${genre}`), ofKind].join(
                " ",
              );
            const byLinks = "incoming_links_desc";
            const found = yield* searchIds(query(genres), byLinks);
            const wider =
              found.length < enoughNeighbours && genres.length > 1
                ? yield* searchIds(query(genres.slice(0, 1)), byLinks)
                : found;
            return wider.filter((other) => other !== id);
          }),
        );

      return WikidataCatalog.of({
        search: (query, language) =>
          Effect.gen(function* () {
            const words = searchWords(query);
            if (words === "") return { results: [] };
            const languages = languagesOf(language);
            const either = Object.values(tmdbProperty).join("|");
            const ids = yield* remembered(
              `wd:search:${words}`,
              decodeIds,
              () => searchTtlSeconds,
              searchIds(`${words} haswbstatement:${either}`),
            );
            const found = yield* items(ids, languages);
            // Text relevance alone puts "Dune" (2021) tenth; the most linked title first is the
            // one meant far more often.
            const byPopularity = ids
              .flatMap((id) => Option.toArray(Option.fromNullishOr(found.get(id))))
              .toSorted((left, right) => (right.links ?? 0) - (left.links ?? 0));
            return {
              results: byPopularity.flatMap((item) =>
                Option.toArray(summaryOf(item, kindOf(item))),
              ),
            };
          }).pipe(Effect.catchTag("TitleNotFound", () => Effect.succeed({ results: [] }))),
        details: (kind, tmdb, country, language) =>
          Effect.gen(function* () {
            const languages = languagesOf(language);
            const id = yield* idOf(kind, tmdb);
            if (id === undefined) return yield* new TitleNotFound();
            const item = (yield* items([id], languages)).get(id);
            if (item === undefined) return yield* new TitleNotFound();
            const summary = Option.getOrUndefined(summaryOf(item, kind));
            if (summary === undefined) {
              return yield* new TitlesUnavailable({ reason: "wikidata-unreadable" });
            }
            const genres = yield* labels(item.genres.slice(0, genresShown), languages);
            const decoded = decodeDetails({
              ...summary,
              overview: item.description ?? "",
              genres,
              watch: { country, stream: [], rentOrBuy: [] },
            });
            return yield* Option.match(decoded, {
              onNone: () => Effect.fail(new TitlesUnavailable({ reason: "wikidata-unreadable" })),
              onSome: Effect.succeed,
            });
          }),
        recommendations: (seeds, language) =>
          Effect.gen(function* () {
            const languages = languagesOf(language);
            const lists = yield* Effect.forEach(
              seeds,
              (seed) =>
                Effect.gen(function* () {
                  const ids = yield* neighbours(seed, languages);
                  const found = yield* items(ids, languages);
                  return ids.flatMap((id) => {
                    const item = found.get(id);
                    return item === undefined ? [] : Option.toArray(summaryOf(item, seed.kind));
                  });
                }).pipe(Effect.catchTag("TitleNotFound", () => Effect.succeed([]))),
              { concurrency: parallelRequests },
            );
            return { results: interleave(seeds, lists) };
          }),
      });
    }),
  );
}

const parse = (body: string) =>
  Effect.try({
    try: (): unknown => JSON.parse(body),
    catch: (cause) => new TitlesUnavailable({ reason: "wikidata-unreadable", cause }),
  });

/** A cached JSON value read back through `decode`; anything unreadable is `None`. */
const fromJson =
  <A>(decode: (value: unknown) => Option.Option<A>) =>
  (body: string): Option.Option<A> => {
    try {
      return decode(JSON.parse(body));
    } catch {
      return Option.none();
    }
  };
const decodeItem = fromJson(Schema.decodeUnknownOption(Schema.NullOr(Item)));
const decodeIds = fromJson(Schema.decodeUnknownOption(Ids));
const decodeLabel = fromJson(Schema.decodeUnknownOption(Schema.String));

const decodeSummary = Schema.decodeUnknownOption(TitleSummary);
const isYear = Schema.is(ReleaseYear);
const decodeDetails = Schema.decodeUnknownOption(TitleDetails);

// Wikidata's JSON is read field by field, so one odd claim drops that field and not the title.
const record = (value: unknown): Readonly<Record<string, unknown>> =>
  typeof value === "object" && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
const list = (value: unknown): ReadonlyArray<unknown> => (Array.isArray(value) ? value : []);
const text = (value: unknown): string | undefined =>
  typeof value === "string" && value.trim() !== "" ? value.trim() : undefined;

const chunks = <A>(values: ReadonlyArray<A>, size: number): ReadonlyArray<ReadonlyArray<A>> =>
  Array.from({ length: Math.ceil(values.length / size) }, (_, at) =>
    values.slice(at * size, (at + 1) * size),
  );

/** `pt-BR` asks for `pt-br`, then `pt`, then English: Wikidata's codes are lower case. */
export const languagesOf = (language: string): ReadonlyArray<string> => {
  const exact = language.toLowerCase();
  const base = exact.split("-")[0] ?? exact;
  return [...new Set([exact, base, "en"])];
};

/**
 * The typed words, lower case, with everything but letters, digits and a few joiners dropped, so
 * a query can never carry CirrusSearch keywords (`insource:`, `haswbstatement:`) or quotes.
 */
export const searchWords = (query: string): string =>
  query
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s'&.-]/gu, " ")
    .trim()
    .replace(/\s+/g, " ");

const kindOf = (item: Item): MediaKind => (item.movie !== undefined ? "movie" : "tv");

const summaryOf = (item: Item, kind: MediaKind): Option.Option<TitleSummary> =>
  decodeSummary({
    kind,
    tmdb: item[kind],
    title: item.title,
    ...present({
      year: item.year,
      ...(kind === "movie" ? { runtime: item.runtime } : { seasons: item.seasons }),
    }),
  });

/** The fields that are not `undefined`, so an optional key is left out rather than set. */
const present = <T extends Record<string, unknown>>(fields: T) =>
  Object.fromEntries(Object.entries(fields).filter(([, value]) => value !== undefined));

/** The values of a property's claims, deprecated ones and "no value" left out. */
const values = (claims: Readonly<Record<string, unknown>>, property: string) =>
  list(claims[property]).flatMap((claim) => {
    const entry = record(claim);
    if (entry["rank"] === "deprecated") return [];
    const value = record(record(entry["mainsnak"])["datavalue"])["value"];
    return value === undefined ? [] : [value];
  });

const tmdbNumber = (claims: Readonly<Record<string, unknown>>, kind: MediaKind) => {
  const found = values(claims, tmdbProperty[kind])
    .map((value) => (typeof value === "string" && /^[1-9][0-9]{0,9}$/.test(value) ? +value : 0))
    .find((number) => number > 0);
  return found;
};

/** The earliest year among the claims, from times precise to the year or finer. */
const earliestYear = (
  claims: Readonly<Record<string, unknown>>,
  properties: ReadonlyArray<string>,
) => {
  const yearPrecision = 9;
  const years = properties.flatMap((property) =>
    values(claims, property).flatMap((value) => {
      const time = record(value);
      const precision = time["precision"];
      const year = /^\+(\d{4})-/.exec(text(time["time"]) ?? "")?.[1];
      return typeof precision === "number" && precision >= yearPrecision && year !== undefined
        ? [Number(year)]
        : [];
    }),
  );
  const earliest = years.length === 0 ? undefined : Math.min(...years);
  return isYear(earliest) ? earliest : undefined;
};

const wholeAmount = (value: unknown, scale: number) => {
  const amount = Math.round(Number(text(record(value)["amount"])) * scale);
  return Number.isInteger(amount) && amount >= 1 ? amount : undefined;
};

const runtimeOf = (claims: Readonly<Record<string, unknown>>) =>
  values(claims, duration)
    .map((value) => {
      const scale = minutesPerUnit[text(record(value)["unit"]) ?? ""];
      return scale === undefined ? undefined : wholeAmount(value, scale);
    })
    .find((minutes) => minutes !== undefined);

const seasonsOf = (claims: Readonly<Record<string, unknown>>) =>
  values(claims, seasonCount)
    .map((value) => wholeAmount(value, 1))
    .find((count) => count !== undefined);

const labelOf = (
  labels: Readonly<Record<string, unknown>>,
  languages: ReadonlyArray<string>,
): string | undefined =>
  languages
    .map((language) => text(record(labels[language])["value"]))
    .find((label) => label !== undefined);

const itemOf = (
  entity: Readonly<Record<string, unknown>>,
  languages: ReadonlyArray<string>,
): Item | undefined => {
  const claims = record(entity["claims"]);
  const movie = tmdbNumber(claims, "movie");
  const tv = tmdbNumber(claims, "tv");
  if (movie === undefined && tv === undefined) return undefined;
  const originalTitle = values(claims, titleProperty)
    .map((value) => text(record(value)["text"]))
    .find((title) => title !== undefined);
  const genres = values(claims, genreProperty).flatMap((value) => {
    const id = text(record(value)["id"]);
    return id === undefined ? [] : [id];
  });
  return {
    ...present({
      movie,
      tv,
      title: labelOf(record(entity["labels"]), languages) ?? originalTitle,
      year: earliestYear(
        claims,
        movie !== undefined ? [publicationDate] : [startTime, publicationDate],
      ),
      runtime: runtimeOf(claims),
      seasons: seasonsOf(claims),
      description: labelOf(record(entity["descriptions"]), languages),
      links: Object.keys(record(entity["sitelinks"])).length,
    }),
    genres,
  };
};
