import { Effect, Layer, Option, Schema } from "effect";
import { describe, expect, it } from "vitest";
import { FlagsUnavailable } from "@billet/backend-flags/flags-error";
import { type Experiment, registry } from "@billet/backend-flags/experiments";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { makeInMemoryPairingRepository } from "@billet/backend-pairing/test/in-memory-pairing-repository";
import { PaymentsConfig, settingsForStage } from "@billet/backend-payments/payments-config";
import { TitleSourceChoice } from "@billet/backend-titles/title-source";
import { Wikidata } from "@billet/backend-titles/wikidata";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { titlesFreeKey, TitleSourceChoiceLive } from "../src/title-source-choice-live.ts";
import { userAgent, WikidataLive } from "../src/wikidata-live.ts";

describe("WikidataLive", () => {
  const ask = (fetcher: typeof fetch) =>
    Effect.runPromise(
      Wikidata.use((wikidata) => wikidata.get({ action: "query", srsearch: "dune" })).pipe(
        Effect.provide(WikidataLive(fetcher)),
        Effect.result,
      ),
    );

  it("names itself with a contact and no personal data, and asks for JSON", async () => {
    const seen: Array<{ url: string; agent: string | null }> = [];
    const fetcher: typeof fetch = async (input, init) => {
      seen.push({ url: String(input), agent: new Headers(init?.headers).get("user-agent") });
      return new Response('{"query":{}}');
    };
    const result = await ask(fetcher);
    expect(result._tag).toBe("Success");
    expect(seen).toEqual([
      {
        url: "https://www.wikidata.org/w/api.php?action=query&srsearch=dune&format=json",
        agent: userAgent,
      },
    ]);
    expect(userAgent).toMatch(/^OurioTitles\/\d+\.\d+ \(https:\/\/[^ ;]+; [^)]+\) bot$/);
    expect(userAgent).not.toMatch(/@/);
  });

  it("answers a 429 as busy for Retry-After, and 5 seconds when it names no time", async () => {
    const busy = (headers: HeadersInit) => async () => new Response("", { status: 429, headers });
    const timed = await ask(busy({ "retry-after": "12" }));
    const untimed = await ask(busy({}));
    expect(timed).toMatchObject({ _tag: "Failure", failure: { retryAfterSeconds: 12 } });
    expect(untimed).toMatchObject({ _tag: "Failure", failure: { retryAfterSeconds: 5 } });
  });

  it("answers other failures as unavailable, without the body", async () => {
    const result = await ask(async () => new Response("secret echo", { status: 403 }));
    expect(result).toMatchObject({
      _tag: "Failure",
      failure: { _tag: "TitlesUnavailable", reason: "wikidata-status-403" },
    });
    expect(JSON.stringify(result)).not.toContain("secret echo");
  });
});

describe("TitleSourceChoiceLive", () => {
  const ana = Schema.decodeSync(UserId)("ana");
  const solo = Schema.decodeSync(UserId)("solo");
  const pair = Schema.decodeSync(PairId)("pair-1");
  const key = Schema.decodeSync(ExperimentKey)(titlesFreeKey);
  const variant = Schema.decodeSync(VariantId);

  const pairing: PairingRepository["Service"] = {
    ...makeInMemoryPairingRepository().repository,
    findPair: (userId) => Effect.succeed(userId === ana ? Option.some(pair) : Option.none()),
  };

  const titlesFree = registry.find((experiment) => experiment.key === titlesFreeKey);

  const flagsWith = (options: {
    readonly variant?: string;
    readonly everyone?: Partial<Experiment>;
    readonly broken?: boolean;
  }) =>
    FlagsService.of({
      flagsFor: () => Effect.die("unused"),
      assignPair: () => Effect.die("unused"),
      current: options.broken
        ? Effect.fail(new FlagsUnavailable({ reason: "down" }))
        : Effect.succeed(titlesFree === undefined ? [] : [{ ...titlesFree, ...options.everyone }]),
      explain: () =>
        options.broken
          ? Effect.fail(new FlagsUnavailable({ reason: "down" }))
          : Effect.succeed([
              {
                key,
                variant: options.variant === undefined ? undefined : variant(options.variant),
                reason: "entered",
              },
            ]),
    });

  const choose = (
    userId: UserId,
    flags: FlagsService["Service"],
    stage: string | undefined = "prod",
  ) =>
    Effect.runPromise(
      TitleSourceChoice.use((choice) => choice.forCaller(userId, "1.1")).pipe(
        Effect.provide(
          TitleSourceChoiceLive.pipe(
            Layer.provide(
              Layer.mergeAll(
                Layer.succeed(FlagsService, flags),
                Layer.succeed(PairingRepository, pairing),
                PaymentsConfig.with(settingsForStage(stage, [])),
              ),
            ),
          ),
        ),
      ),
    );

  it("is registered off, so stage and prod keep TMDB until the owner turns it on", () => {
    expect(titlesFree).toMatchObject({ default: "off", status: "draft", killed: false });
  });

  it("follows the flag for a pair", async () => {
    expect(await choose(ana, flagsWith({ variant: "on" }))).toBe("wikidata");
    expect(await choose(ana, flagsWith({ variant: "off" }))).toBe("tmdb");
    expect(await choose(ana, flagsWith({}))).toBe("tmdb");
  });

  it("gives a caller with no pair Wikidata only once it is on for everyone", async () => {
    expect(await choose(solo, flagsWith({ variant: "on" }))).toBe("tmdb");
    const everyone = { status: "running", default: variant("on") } as const;
    expect(await choose(solo, flagsWith({ everyone }))).toBe("wikidata");
    expect(await choose(solo, flagsWith({ everyone: { ...everyone, killed: true } }))).toBe("tmdb");
  });

  it("always gives the dev stage Wikidata, and TMDB when the flags can't be read", async () => {
    expect(await choose(ana, flagsWith({ variant: "off" }), "dev")).toBe("wikidata");
    expect(await choose(ana, flagsWith({ broken: true }))).toBe("tmdb");
  });
});
