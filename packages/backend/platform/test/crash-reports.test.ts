import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { Cause } from "effect";
import { crashError, sentryOptions, withCrashReports } from "../src/crash-reports.ts";
import { withRequestSpan } from "../src/observability.ts";

const dsn = "https://0123456789abcdef0123456789abcdef@o1.ingest.de.sentry.io/2";

interface Sent {
  readonly url: string;
  readonly body: string;
}

/** Keeps the envelopes Sentry's transport would post. */
const envelopeSink = () => {
  const sent: Array<Sent> = [];
  const send: typeof fetch = async (input, init) => {
    const body = init?.body;
    sent.push({
      url: String(input instanceof Request ? input.url : input),
      body: typeof body === "string" ? body : new TextDecoder().decode(body as Uint8Array),
    });
    return new Response("{}", { status: 200 });
  };
  return { sent, send };
};

/** A request carrying everything a report must leave out. */
const personalRequest = () =>
  new Request("https://billet.test/v1/notes?code=QUOKKA42&email=ana%40example.com", {
    method: "POST",
    headers: {
      "cf-ray": "8d2f0a1b2c3d4e5f-LHR",
      authorization: "Bearer s3cret-session-token",
      cookie: "session=s3cret-cookie",
      "x-forwarded-for": "203.0.113.7",
    },
    body: JSON.stringify({ text: "note body quokka" }),
  });

const crashingWorker = (send: typeof fetch) =>
  withCrashReports<{ SENTRY_WORKER_DSN?: string; STAGE?: string }>(
    {
      fetch: (request) =>
        withRequestSpan(request, async () => {
          throw new TypeError("note body quokka and token s3cret");
        }),
    },
    send,
  );

/** One envelope per event; a Worker may also send a session or client report. */
const eventEnvelopes = (sent: ReadonlyArray<Sent>) =>
  sent.filter((one) => one.body.includes('"type":"event"'));

describe("crash reports", () => {
  // Sentry keeps one client per isolate, made by the first wrapped call: a test that wraps a call
  // without a DSN would leave a client that sends nothing for the next test.
  it("are off without a DSN", () => {
    expect(sentryOptions({})).toBeUndefined();
    expect(sentryOptions({ SENTRY_WORKER_DSN: "  " })).toBeUndefined();
    expect(sentryOptions({ SENTRY_WORKER_DSN: dsn, STAGE: "prod" })).toMatchObject({
      dsn,
      environment: "prod",
      maxBreadcrumbs: 0,
      dataCollection: { userInfo: false, cookies: false, httpHeaders: false, httpBodies: [] },
    });
  });

  it("send a crashed request as its type, stack and labels, and nothing personal", async () => {
    const { sent, send } = envelopeSink();
    const ctx = createExecutionContext();
    const env = { SENTRY_WORKER_DSN: dsn, STAGE: "dev" };
    const response = await crashingWorker(send).fetch!(personalRequest() as never, env, ctx);
    await waitOnExecutionContext(ctx);

    expect(response.status).toBe(500);
    const events = eventEnvelopes(sent);
    expect(events).toHaveLength(1);
    const event = events[0]!;
    expect(event.url).toContain("o1.ingest.de.sentry.io/api/2/envelope/");
    expect(event.body).toContain('"type":"TypeError"');
    expect(event.body).toContain('"route":"POST /v1/notes"');
    expect(event.body).toContain('"request_id":"8d2f0a1b2c3d4e5f-LHR"');
    expect(event.body).toContain('"environment":"dev"');
    for (const personal of [
      "quokka",
      "s3cret",
      "QUOKKA42",
      "ana@example.com",
      "ana%40example.com",
      "203.0.113.7",
      "/v1/notes?",
      "authorization",
      "cookie",
    ]) {
      expect(event.body).not.toContain(personal);
    }
  });

  it("name a typed failure by its tag, without its fields", () => {
    const error = crashError(Cause.fail({ _tag: "NotesUnavailable", reason: "quokka" }));
    expect(error.name).toBe("NotesUnavailable");
    expect(error.message).toBe("");
  });
});
