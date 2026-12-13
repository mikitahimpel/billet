import { afterEach, describe, expect, it, vi } from "vitest";
import { Cause, Effect, Layer } from "effect";
import { HttpClient, HttpClientResponse } from "effect/http";
import {
  CrashReports,
  crashError,
  crashReportsConfig,
  sentryCrashReports,
} from "../src/crash-reports.ts";
import { withRequestSpan } from "../src/observability.ts";

const dsn = "https://0123456789abcdef0123456789abcdef@o1.ingest.de.sentry.io/2";

interface Sent {
  readonly url: string;
  readonly body: string;
}

const decode = (body: unknown): string =>
  typeof body === "string" ? body : new TextDecoder().decode(body as Uint8Array);

/** An `HttpClient` that keeps what Sentry's transport posts. */
const envelopeClient = () => {
  const sent: Array<Sent> = [];
  const layer = Layer.succeed(
    HttpClient.HttpClient,
    HttpClient.make((request, url) => {
      const body = request.body._tag === "Uint8Array" ? decode(request.body.body) : "";
      sent.push({ url: url.toString(), body });
      return Effect.succeed(HttpClientResponse.fromWeb(request, new Response("{}")));
    }),
  );
  return { sent, layer };
};

/** One envelope per event; a client may also send a client report. */
const eventEnvelopes = (sent: ReadonlyArray<Sent>) =>
  sent.filter((one) => one.body.includes('"type":"event"'));

/** The client's address, the one thing of the request a report carries. */
const clientAddress = "198.51.100.23";

/** A request carrying everything a report must leave out, and the client's address. */
const personalRequest = () =>
  new Request("https://billet.test/v1/notes?code=QUOKKA42&email=ana%40example.com", {
    method: "POST",
    headers: {
      "cf-ray": "8d2f0a1b2c3d4e5f-LHR",
      authorization: "Bearer s3cret-session-token",
      cookie: "session=s3cret-cookie",
      "x-forwarded-for": "203.0.113.7",
      "cf-connecting-ip": clientAddress,
    },
    body: JSON.stringify({ text: "note body quokka" }),
  });

const personal = [
  "quokka",
  "s3cret",
  "QUOKKA42",
  "ana@example.com",
  "ana%40example.com",
  "203.0.113.7",
  "/v1/notes?",
  "authorization",
  "cookie",
];

afterEach(() => {
  vi.restoreAllMocks();
});

describe("crash reports", () => {
  it("are off without a DSN Sentry can read", () => {
    expect(crashReportsConfig({})).toBeUndefined();
    expect(crashReportsConfig({ SENTRY_WORKER_DSN: "  " })).toBeUndefined();
    expect(crashReportsConfig({ SENTRY_WORKER_DSN: "not a dsn" })).toBeUndefined();
    expect(crashReportsConfig({ SENTRY_WORKER_DSN: dsn, STAGE: "prod" })).toMatchObject({
      dsn,
      environment: "prod",
    });
    expect(crashReportsConfig({ SENTRY_WORKER_DSN: dsn })?.environment).toBe("local");
    // `alchemy dev` names the stage after the developer.
    expect(crashReportsConfig({ SENTRY_WORKER_DSN: dsn, STAGE: "dev_ana" })?.environment).toBe(
      "local",
    );
  });

  it("send a crash with its type, labels and span, and none of its message", async () => {
    const { sent, layer } = envelopeClient();
    const config = crashReportsConfig({
      SENTRY_WORKER_DSN: dsn,
      SENTRY_RELEASE: "0123abc",
      STAGE: "dev",
    })!;
    const traceId = await Effect.runPromise(
      Effect.gen(function* () {
        const reporter = yield* CrashReports;
        const span = yield* Effect.currentSpan;
        yield* reporter.report(Cause.die(new TypeError("note body quokka and token s3cret")), {
          where: "request crashed",
          route: "POST /v1/notes",
        });
        yield* reporter.flush;
        return span.traceId;
      }).pipe(
        Effect.withSpan("http.request"),
        Effect.provide(sentryCrashReports(config).pipe(Layer.provide(layer))),
      ),
    );

    const events = eventEnvelopes(sent);
    expect(events).toHaveLength(1);
    const event = events[0]!;
    expect(event.url).toContain("o1.ingest.de.sentry.io/api/2/envelope/");
    expect(event.body).toContain('"type":"TypeError"');
    expect(event.body).toContain('"route":"POST /v1/notes"');
    expect(event.body).toContain('"environment":"dev"');
    expect(event.body).toContain(`"trace_id":"${traceId}"`);
    // The names and the release the deploy uploads the source maps under.
    expect(event.body).toContain('"release":"0123abc"');
    expect(event.body).toContain('"name":"sentry.javascript.cloudflare"');
    expect(event.body).toMatch(/"filename":"app:\/\/\/[^"/]+\.(?:ts|js)"/);
    // Outside a request there is no address, and Sentry must not take Cloudflare's.
    expect(event.body).not.toContain("ip_address");
    expect(event.body).toContain('"infer_ip":"never"');
    for (const text of personal) expect(event.body).not.toContain(text);
  });

  it("send an unhandled failure labelled from its span's route and ray id only", async () => {
    const { sent, layer } = envelopeClient();
    const config = crashReportsConfig({ SENTRY_WORKER_DSN: dsn, STAGE: "prod" })!;
    await Effect.runPromise(
      Effect.gen(function* () {
        yield* Effect.exit(
          Effect.die(new TypeError("quokka")).pipe(
            Effect.withErrorReporting,
            Effect.withSpan("http.request", {
              attributes: {
                "http.route": "GET /v1/flags",
                "request.id": "8d2f0a1b2c3d4e5f-LHR",
                "pair.ref": "s3cret-pair",
              },
            }),
          ),
        );
        const reporter = yield* CrashReports;
        yield* reporter.flush;
      }).pipe(Effect.provide(sentryCrashReports(config).pipe(Layer.provide(layer)))),
    );

    const events = eventEnvelopes(sent);
    expect(events).toHaveLength(1);
    const event = events[0]!;
    expect(event.body).toContain('"where":"unhandled failure"');
    expect(event.body).toContain('"route":"GET /v1/flags"');
    expect(event.body).toContain('"request_id":"8d2f0a1b2c3d4e5f-LHR"');
    expect(event.body).not.toContain("pair");
    for (const text of personal) expect(event.body).not.toContain(text);
  });

  it("send nothing for an interruption", async () => {
    const { sent, layer } = envelopeClient();
    const config = crashReportsConfig({ SENTRY_WORKER_DSN: dsn })!;
    await Effect.runPromise(
      Effect.gen(function* () {
        const reporter = yield* CrashReports;
        yield* reporter.report(Cause.interrupt(), {});
        yield* reporter.flush;
      }).pipe(Effect.provide(sentryCrashReports(config).pipe(Layer.provide(layer)))),
    );
    expect(sent).toHaveLength(0);
  });

  it("label a crashed request with its route and ray id, and leave the request out", async () => {
    const sent: Array<Sent> = [];
    vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      sent.push({ url: String(input), body: decode(init?.body) });
      return new Response("{}");
    });
    const response = await withRequestSpan(
      personalRequest(),
      { SENTRY_WORKER_DSN: dsn, STAGE: "dev" },
      async () => {
        throw new TypeError("note body quokka and token s3cret");
      },
    );

    expect(response.status).toBe(500);
    const events = eventEnvelopes(sent);
    expect(events).toHaveLength(1);
    const event = events[0]!;
    expect(event.body).toContain('"where":"request crashed"');
    expect(event.body).toContain('"route":"POST /v1/notes"');
    expect(event.body).toContain('"request_id":"8d2f0a1b2c3d4e5f-LHR"');
    expect(event.body).toContain(`"user":{"ip_address":"${clientAddress}"}`);
    expect(event.body).toContain('"infer_ip":"never"');
    for (const text of personal) expect(event.body).not.toContain(text);
  });

  it("give an unhandled failure in a request the client's address", async () => {
    const sent: Array<Sent> = [];
    vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
      sent.push({ url: String(input), body: decode(init?.body) });
      return new Response("{}");
    });
    await withRequestSpan(personalRequest(), { SENTRY_WORKER_DSN: dsn }, (context) =>
      Effect.runPromiseWith(context)(
        Effect.exit(Effect.die(new TypeError("quokka")).pipe(Effect.withErrorReporting)).pipe(
          Effect.as(new Response(null, { status: 500 })),
        ),
      ),
    );

    const events = eventEnvelopes(sent);
    expect(events).toHaveLength(1);
    const event = events[0]!;
    expect(event.body).toContain('"where":"unhandled failure"');
    expect(event.body).toContain(`"user":{"ip_address":"${clientAddress}"}`);
    for (const text of personal) expect(event.body).not.toContain(text);
  });

  it("send nothing without a DSN", async () => {
    const fetchSpy = vi.spyOn(globalThis, "fetch");
    await withRequestSpan(personalRequest(), {}, async () => {
      throw new TypeError("boom");
    });
    expect(fetchSpy).not.toHaveBeenCalled();
  });

  it("name a typed failure by its tag, without its fields", () => {
    const error = crashError(Cause.fail({ _tag: "NotesUnavailable", reason: "quokka" }));
    expect(error.name).toBe("NotesUnavailable");
    expect(error.message).toBe("");
  });
});
