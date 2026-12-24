import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { beforeEach, describe, expect, it } from "vitest";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { AuthRejected } from "@billet/backend-auth/auth-error";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { titlePath } from "@billet/contracts-http-api/routes";
import { TitleDetails, TitleSearchResponse } from "@billet/contracts-http-api/titles";
import { TitleCache } from "../src/title-cache.ts";
import { TitleCatalog } from "../src/title-catalog.ts";
import { TitleSourceChoice } from "../src/title-source.ts";
import { TitlesBusy, TitlesUnavailable } from "../src/titles-error.ts";
import { TitlesRoutes } from "../src/titles-routes.ts";
import { Tmdb } from "../src/tmdb.ts";
import { Wikidata } from "../src/wikidata.ts";
import { languagesOf, searchWords, WikidataCatalog } from "../src/wikidata-catalog.ts";

const FakeAuth = Layer.succeed(
  AuthService,
  AuthService.of({
    issueChallenge: Effect.die("unused"),
    signInAnonymously: () => Effect.die("unused"),
    signInWithApple: () => Effect.die("unused"),
    linkApple: () => Effect.die("unused"),
    account: () => Effect.die("unused"),
    signOut: () => Effect.die("unused"),
    registerPushToken: () => Effect.die("unused"),
    forgetPushToken: () => Effect.die("unused"),
    authenticate: (token) =>
      Redacted.value(token) === "good"
        ? Effect.succeed({
            userId: Schema.decodeSync(UserId)("ana"),
            deviceId: Schema.decodeSync(DeviceId)("device"),
            sessionHash: "hash",
          } satisfies Principal)
        : Effect.fail(new AuthRejected({ reason: "session-unknown" })),
  }),
);

const NoTmdb = Layer.succeed(Tmdb, Tmdb.of({ get: () => Effect.die("TMDB must not be asked") }));

// Wikidata's own shapes (formatversion 2), trimmed to the claims read.
const time = (iso: string, precision = 11) => ({
  mainsnak: { datavalue: { value: { time: `+${iso}T00:00:00Z`, precision } } },
  rank: "normal",
});
const string = (value: string, rank = "normal") => ({
  mainsnak: { datavalue: { value } },
  rank,
});
const item = (id: string) => ({ mainsnak: { datavalue: { value: { id } } }, rank: "normal" });
const amount = (value: string, unit: string) => ({
  mainsnak: { datavalue: { value: { amount: value, unit } } },
  rank: "normal",
});
const label = (language: string, value: string) => ({ [language]: { language, value } });
const minute = "http://www.wikidata.org/entity/Q7727";
const hour = "http://www.wikidata.org/entity/Q25235";

const entities: Readonly<Record<string, Record<string, unknown>>> = {
  Q20382729: {
    labels: { ...label("en", "Arrival"), ...label("pt", "A Chegada") },
    descriptions: label("en", "2016 film directed by Denis Villeneuve"),
    sitelinks: { enwiki: {}, dewiki: {}, ptwiki: {} },
    claims: {
      P4947: [string("999", "deprecated"), string("329865")],
      P577: [time("2016-11-11"), time("2016-09-01"), time("2010-01-01", 7)],
      P136: [item("Q130232"), item("Q471839")],
      P2047: [amount("+116", minute)],
      P1476: [{ mainsnak: { datavalue: { value: { text: "Arrival", language: "en" } } } }],
    },
  },
  Q101096725: {
    labels: label("en", "Severance"),
    claims: {
      P4983: [string("95396")],
      P580: [time("2022-02-18")],
      P2437: [amount("+2", "1")],
      P136: [item("Q1366112")],
    },
  },
  Q7: {
    labels: label("en", "Contact"),
    sitelinks: { enwiki: {} },
    claims: { P4947: [string("686")], P577: [time("1997-07-11")], P136: [item("Q471839")] },
  },
  Q8: {
    labels: {},
    claims: {
      P4947: [string("157336")],
      P1476: [{ mainsnak: { datavalue: { value: { text: "Interstellar", language: "en" } } } }],
      P2047: [amount("+2.8", hour)],
    },
  },
  Q9: { labels: label("en", "Silo"), claims: { P4983: [string("125988")] } },
  // A book that matched the words: no TMDB number, so never a result.
  Q999: { labels: label("en", "Arrival (novel)"), claims: {} },
  Q130232: { labels: { ...label("en", "drama film"), ...label("pt", "filme de drama") } },
  Q471839: { labels: label("en", "science fiction film") },
};

const searches: Readonly<Record<string, ReadonlyArray<string>>> = {
  "arrival haswbstatement:P4947|P4983": ["Q20382729", "Q999"],
  "first contact haswbstatement:P4947|P4983": ["Q7", "Q20382729"],
  "haswbstatement:P4947=329865": ["Q20382729"],
  "haswbstatement:P4983=95396": ["Q101096725"],
  "haswbstatement:P136=Q130232 haswbstatement:P136=Q471839 haswbstatement:P4947": [
    "Q20382729",
    "Q7",
  ],
  "haswbstatement:P136=Q130232 haswbstatement:P4947": ["Q8", "Q20382729", "Q7"],
  "haswbstatement:P136=Q1366112 haswbstatement:P4983": ["Q101096725", "Q9"],
};

let calls: Array<Readonly<Record<string, string>>> = [];
let busyFor: number | undefined;
let failing = false;

const answer = (params: Readonly<Record<string, string>>): unknown => {
  if (failing) return { error: { code: "internal_api_error", info: "boom" } };
  if (params["list"] === "search") {
    const found = searches[params["srsearch"] ?? ""] ?? [];
    return { query: { search: found.map((title) => ({ ns: 0, title })) } };
  }
  const requested = (params["languages"] ?? "").split("|");
  const asked = (params["ids"] ?? "").split("|");
  return {
    entities: Object.fromEntries(
      asked.map((id): readonly [string, unknown] => {
        const entity = entities[id];
        if (entity === undefined) return [id, { id, missing: "" }];
        const labels = (entity["labels"] ?? {}) as Record<string, unknown>;
        const kept = Object.fromEntries(
          Object.entries(labels).filter(([language]) => requested.includes(language)),
        );
        return [id, { ...entity, labels: kept }];
      }),
    ),
  };
};

const FakeWikidata = Layer.succeed(
  Wikidata,
  Wikidata.of({
    get: (params) =>
      Effect.suspend((): Effect.Effect<string, TitlesBusy | TitlesUnavailable> => {
        calls.push(params);
        if (busyFor !== undefined) {
          return Effect.fail(new TitlesBusy({ retryAfterSeconds: busyFor }));
        }
        return Effect.succeed(JSON.stringify(answer(params)));
      }),
  }),
);

let handler: (request: Request) => Promise<Response>;

beforeEach(() => {
  calls = [];
  busyFor = undefined;
  failing = false;
  const web = HttpRouter.toWebHandler(
    TitlesRoutes.pipe(
      Layer.provide(
        Layer.mergeAll(
          FakeAuth,
          TitleCatalog.layer,
          WikidataCatalog.layer,
          TitleSourceChoice.always("wikidata"),
        ),
      ),
      Layer.provide(Layer.mergeAll(NoTmdb, FakeWikidata, TitleCache.memory())),
    ),
    { disableLogger: true },
  );
  handler = (request) => web.handler(request);
  return web.dispose;
});

const get = (path: string) =>
  handler(new Request(`http://billet.test${path}`, { headers: { authorization: "Bearer good" } }));
const searchFor = async (q: string, lang = "en") => {
  const response = await get(`/v1/titles/search?q=${encodeURIComponent(q)}&lang=${lang}`);
  expect(response.status).toBe(200);
  return Schema.decodeUnknownSync(TitleSearchResponse)(await response.json()).results;
};
const detailsOf = async (path: string) => {
  const response = await get(path);
  expect(response.status).toBe(200);
  return Schema.decodeUnknownSync(TitleDetails)(await response.json());
};
const searchesAsked = () => calls.filter((call) => call["list"] === "search");

describe("search from Wikidata", () => {
  it("finds items with a TMDB number and answers them in TMDB's shape, with no poster", async () => {
    expect(await searchFor("  Arrival ")).toEqual([
      { kind: "movie", tmdb: 329865, title: "Arrival", year: 2016, runtime: 116 },
    ]);
    expect(calls[0]).toMatchObject({
      action: "query",
      list: "search",
      srsearch: "arrival haswbstatement:P4947|P4983",
      formatversion: "2",
    });
    expect(calls[1]).toMatchObject({
      action: "wbgetentities",
      ids: "Q20382729|Q999",
      languages: "en",
      languagefallback: "1",
    });
    expect(calls).toHaveLength(2);
  });

  it("puts the most linked title first", async () => {
    const found = await searchFor("first contact");
    expect(found.map((title) => title.title)).toEqual(["Arrival", "Contact"]);
    expect(calls[1]).toMatchObject({ props: "labels|descriptions|claims|sitelinks" });
  });

  it("names a title in the caller's language where Wikidata has it", async () => {
    expect((await searchFor("arrival", "pt-BR"))[0]?.title).toBe("A Chegada");
    expect(calls[1]).toMatchObject({ languages: "pt-br|pt|en" });
  });

  it("keeps search keywords and quotes out of what it sends", async () => {
    await searchFor('dune" insource:/x/ haswbstatement:P31=Q5');
    expect(calls[0]?.["srsearch"]).toBe(
      "dune insource x haswbstatement p31 q5 haswbstatement:P4947|P4983",
    );
    expect(searchWords("  ¿Amélie?  ")).toBe("amélie");
    expect(languagesOf("en")).toEqual(["en"]);
  });

  it("is cached: the same search and the card after it ask little or nothing again", async () => {
    await searchFor("Arrival");
    const asked = calls.length;
    await searchFor("arrival");
    expect(calls).toHaveLength(asked);
    await detailsOf(titlePath("movie", 329865));
    // The item is cached from the search; the id lookup and the genre names are new.
    expect(calls.filter((call) => call["ids"] === "Q20382729")).toEqual([]);
  });

  it("honours a 429: answers it with Retry-After and asks nothing until then", async () => {
    await searchFor("Arrival");
    busyFor = 30;
    const busy = await get("/v1/titles/search?q=dune");
    expect(busy.status).toBe(429);
    expect(busy.headers.get("retry-after")).toBe("30");
    const asked = calls.length;
    expect((await get("/v1/titles/search?q=past%20lives")).status).toBe(429);
    expect(calls).toHaveLength(asked);
    expect(await searchFor("Arrival")).toHaveLength(1);
  });

  it("answers 503 when the API answers an error", async () => {
    failing = true;
    expect((await get("/v1/titles/search?q=dune")).status).toBe(503);
  });
});

describe("details from Wikidata", () => {
  it("finds the item by its TMDB number and answers no providers and no poster", async () => {
    expect(await detailsOf(`${titlePath("movie", 329865)}?country=PT&lang=pt-PT`)).toEqual({
      kind: "movie",
      tmdb: 329865,
      title: "A Chegada",
      year: 2016,
      runtime: 116,
      overview: "2016 film directed by Denis Villeneuve",
      genres: ["filme de drama", "science fiction film"],
      watch: { country: "PT", stream: [], rentOrBuy: [] },
    });
    expect(searchesAsked()[0]?.["srsearch"]).toBe("haswbstatement:P4947=329865");
  });

  it("reads a show's start year and seasons, and a runtime given in hours", async () => {
    const show = await detailsOf(titlePath("tv", 95396));
    expect(show).toMatchObject({ kind: "tv", tmdb: 95396, year: 2022, seasons: 2, overview: "" });
    expect(show.genres).toEqual([]);
  });

  it("answers 404 for a TMDB number Wikidata doesn't know, a saved item from TMDB", async () => {
    expect((await get(titlePath("movie", 1))).status).toBe(404);
    const asked = calls.length;
    expect((await get(titlePath("movie", 1))).status).toBe(404);
    expect(calls).toHaveLength(asked);
  });
});

describe("recommendations from Wikidata", () => {
  it("takes popular titles of the seeds' genres in turn, without repeats or the seeds", async () => {
    const response = await get("/v1/titles/recommendations?ids=movie:329865,tv:95396");
    expect(response.status).toBe(200);
    const found = Schema.decodeUnknownSync(TitleSearchResponse)(await response.json()).results;
    expect(found.map((title) => `${title.kind}:${title.tmdb}`)).toEqual([
      "movie:157336",
      "tv:125988",
      "movie:686",
    ]);
    expect(found[0]).toEqual({ kind: "movie", tmdb: 157336, title: "Interstellar", runtime: 168 });
    expect(searchesAsked().map((call) => call["srsort"])).toContain("incoming_links_desc");
  });

  it("is cached, and a seed Wikidata lacks adds nothing", async () => {
    await get("/v1/titles/recommendations?ids=movie:329865");
    const asked = calls.length;
    await get("/v1/titles/recommendations?ids=movie:329865");
    expect(calls).toHaveLength(asked);
    const none = await get("/v1/titles/recommendations?ids=movie:1");
    expect(Schema.decodeUnknownSync(TitleSearchResponse)(await none.json()).results).toEqual([]);
  });
});
