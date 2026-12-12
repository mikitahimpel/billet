import {
  createStackParser,
  createTransport,
  dedupeIntegration,
  type ErrorEvent,
  eventFiltersIntegration,
  getEnvelopeEndpointWithUrlEncodedAuth,
  linkedErrorsIntegration,
  makeDsn,
  Scope as SentryScope,
  type TransportMakeRequestResponse,
  type TransportRequest,
} from "@sentry/core";
import { nodeStackLineParser, ServerRuntimeClient } from "@sentry/core/server";
import { Cause, Context, Effect, ErrorReporter, Layer, Option } from "effect";
import { HttpClient, HttpClientRequest } from "effect/http";

/**
 * Crash reports to Sentry (docs/observability.md#crash-reports), as an Effect layer: a crash in a
 * traced request or Durable Object call, or an unhandled failure, becomes one Sentry event. The
 * client is made on the first report and posts through Effect's `HttpClient`. Without
 * `SENTRY_WORKER_DSN` the layer is the default reporter, which does nothing.
 */

export interface CrashReportsEnv {
  readonly SENTRY_WORKER_DSN?: string;
  readonly STAGE?: string;
}

/** Fixed labels only: a route template, a span name, Cloudflare's ray id. Never a person. */
export type CrashLabels = Readonly<Record<string, string>>;

export interface CrashReporter {
  readonly report: (cause: Cause.Cause<unknown>, labels: CrashLabels) => Effect.Effect<void>;
}

const noCrashReports: CrashReporter = { report: () => Effect.void };

export const CrashReports = Context.Reference<CrashReporter>(
  "@billet/backend-platform/CrashReports",
  { defaultValue: () => noCrashReports },
);

/** How long a report may hold its request or call while it is sent. */
const sendTimeoutMs = 2_000;

/** The thrown value, or a stand-in named after a typed failure's tag; its message is dropped. */
export const crashError = (cause: Cause.Cause<unknown>): Error => {
  const squashed = Cause.squash(cause);
  // `Effect.tryPromise` wraps what the promise threw; the thrown error names the crash.
  if (Cause.isUnknownError(squashed) && squashed.cause instanceof Error) return squashed.cause;
  if (squashed instanceof Error) return squashed;
  const tag =
    typeof squashed === "object" && squashed !== null && "_tag" in squashed
      ? String(squashed._tag)
      : typeof squashed;
  const error = new Error();
  error.name = tag;
  return error;
};

/**
 * Keeps the exception's type and stack, Sentry's own context (runtime, environment, release) and
 * the labels. Drops the error's message, which can quote the input, and everything about the
 * request or the person: url, query, headers, cookies, body, user, IP, breadcrumbs, extras.
 */
export const scrubEvent = (event: ErrorEvent): ErrorEvent => {
  const values = event.exception?.values?.map(({ value: _value, ...exception }) => exception);
  const scrubbed: ErrorEvent = { ...event, exception: { values: values ?? [] } };
  delete scrubbed.request;
  delete scrubbed.user;
  delete scrubbed.breadcrumbs;
  delete scrubbed.extra;
  delete scrubbed.message;
  delete scrubbed.server_name;
  return scrubbed;
};

export interface CrashReportsConfig {
  readonly dsn: string;
  /** Where envelopes are posted, with the DSN's public key. */
  readonly endpoint: string;
  readonly environment: string;
}

/** Undefined when the stage has no DSN, or one Sentry cannot read. */
export const crashReportsConfig = (env: CrashReportsEnv): CrashReportsConfig | undefined => {
  const dsn = env.SENTRY_WORKER_DSN?.trim() ?? "";
  if (dsn === "") return undefined;
  const components = makeDsn(dsn);
  if (components === undefined) return undefined;
  return {
    dsn,
    endpoint: getEnvelopeEndpointWithUrlEncodedAuth(components),
    environment: env.STAGE || "local",
  };
};

/** Sentry's transport, posting each envelope through `HttpClient`. */
const httpTransport = (
  endpoint: string,
  context: Context.Context<HttpClient.HttpClient>,
): ((request: TransportRequest) => Promise<TransportMakeRequestResponse>) => {
  const run = Effect.runPromiseWith(context);
  return ({ body }) =>
    run(
      HttpClient.execute(
        HttpClientRequest.post(endpoint).pipe(
          typeof body === "string"
            ? HttpClientRequest.bodyText(body, "application/x-sentry-envelope")
            : HttpClientRequest.bodyUint8Array(body, "application/x-sentry-envelope"),
        ),
      ).pipe(
        Effect.map((response) => ({
          statusCode: response.status,
          headers: {
            "x-sentry-rate-limits": response.headers["x-sentry-rate-limits"] ?? null,
            "retry-after": response.headers["retry-after"] ?? null,
          },
        })),
        // Sentry counts a failed send as dropped; the crash itself is already in the logs.
        Effect.orElseSucceed(() => ({})),
      ),
    );
};

/**
 * No tracing, logs, breadcrumbs or default integrations that read the request, the console or
 * outgoing `fetch`: only crashes, scrubbed by `scrubEvent`.
 */
const makeClient = (
  config: CrashReportsConfig,
  context: Context.Context<HttpClient.HttpClient>,
) => {
  const post = httpTransport(config.endpoint, context);
  const client = new ServerRuntimeClient({
    dsn: config.dsn,
    environment: config.environment,
    platform: "javascript",
    runtime: { name: "cloudflare" },
    sendDefaultPii: false,
    stackParser: createStackParser(nodeStackLineParser()),
    integrations: [dedupeIntegration(), eventFiltersIntegration(), linkedErrorsIntegration()],
    maxBreadcrumbs: 0,
    beforeBreadcrumb: () => null,
    beforeSend: scrubEvent,
    transport: (options) => createTransport(options, post),
  });
  client.init();
  return client;
};

/** Joins a report to its `trace` line in Workers Logs and to the span that crashed. */
const currentTrace = Effect.currentSpan.pipe(
  Effect.option,
  Effect.map(Option.map((span) => ({ traceId: span.traceId, spanId: span.spanId }))),
);

const sentryReporter = (client: Effect.Effect<ServerRuntimeClient>): CrashReporter => ({
  report: (cause, labels) =>
    Cause.hasInterruptsOnly(cause)
      ? Effect.void
      : Effect.gen(function* () {
          const sentry = yield* client;
          const trace = yield* currentTrace;
          const scope = new SentryScope();
          scope.setTags(labels);
          if (Option.isSome(trace)) {
            const { traceId, spanId } = trace.value;
            scope.setTags({ trace_id: traceId });
            scope.setPropagationContext({ traceId, parentSpanId: spanId, sampleRand: 1 });
          }
          sentry.captureException(crashError(cause), undefined, scope);
          yield* Effect.promise(() => sentry.flush(sendTimeoutMs));
        }),
});

/**
 * The reporter for `config`, and Effect's `unhandled failure` reporter, which sends in the
 * background: the fiber that failed is already gone.
 */
export const sentryCrashReports = (
  config: CrashReportsConfig,
): Layer.Layer<never, never, HttpClient.HttpClient> =>
  Layer.unwrap(
    Effect.gen(function* () {
      const context = yield* Effect.context<HttpClient.HttpClient>();
      const client = yield* Effect.cached(Effect.sync(() => makeClient(config, context)));
      const reporter = sentryReporter(client);
      const unhandled = ErrorReporter.make(({ cause }) => {
        Effect.runFork(reporter.report(cause, { where: "unhandled failure" }));
      });
      return Layer.mergeAll(
        Layer.succeed(CrashReports, reporter),
        ErrorReporter.layer([unhandled], { mergeWithExisting: true }),
      );
    }),
  );

/** Crash reports for a stage: Sentry's when it has a DSN, otherwise none. */
export const crashReports = (
  env: CrashReportsEnv,
): Layer.Layer<never, never, HttpClient.HttpClient> => {
  const config = crashReportsConfig(env);
  return config === undefined ? Layer.empty : sentryCrashReports(config);
};
