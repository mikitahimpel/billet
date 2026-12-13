import {
  applySdkMetadata,
  createStackParser,
  createTransport,
  dedupeIntegration,
  type ErrorEvent,
  eventFiltersIntegration,
  getEnvelopeEndpointWithUrlEncodedAuth,
  linkedErrorsIntegration,
  makeDsn,
  rewriteFramesIntegration,
  Scope as SentryScope,
  type TransportMakeRequestResponse,
  type TransportRequest,
} from "@sentry/core";
import {
  nodeStackLineParser,
  ServerRuntimeClient,
  type ServerRuntimeClientOptions,
} from "@sentry/core/server";
import { Cause, Context, Effect, ErrorReporter, Layer, Option, Tracer } from "effect";
import { HttpClient, HttpClientRequest } from "effect/http";

/**
 * Crash reports to Sentry (docs/observability.md#crash-reports), as an Effect layer: a crash in a
 * traced request or Durable Object call, or an unhandled failure, becomes one Sentry event. The
 * client is made on the first report and posts through Effect's `HttpClient`; the entry point
 * waits for `flush` before it ends, so nothing is left in flight when the invocation stops.
 * Without `SENTRY_WORKER_DSN` the layer is the default reporter, which does nothing.
 */

export interface CrashReportsEnv {
  readonly SENTRY_WORKER_DSN?: string;
  /** The commit the bundle was built from; its source maps are uploaded under it. */
  readonly SENTRY_RELEASE?: string;
  readonly STAGE?: string;
}

/** Fixed labels only: a route template, a span name, Cloudflare's ray id. Never a person. */
export type CrashLabels = Readonly<Record<string, string>>;

/**
 * The address of the client a request came from, Cloudflare's `CF-Connecting-IP`. A crash report
 * carries it, and Sentry derives a coarse location from it (docs/privacy.md); logs and spans never
 * do. None outside a request, such as in a Durable Object alarm.
 */
export const ClientAddress = Context.Reference<Option.Option<string>>(
  "@billet/backend-platform/ClientAddress",
  { defaultValue: () => Option.none() },
);

export const clientAddressOf = (request: Request): Option.Option<string> =>
  Option.fromNullishOr(request.headers.get("cf-connecting-ip"));

export interface CrashReporter {
  /** Starts sending the report; `flush` waits for it. */
  readonly report: (cause: Cause.Cause<unknown>, labels: CrashLabels) => Effect.Effect<void>;
  /** Waits for queued reports to be sent; returns at once when nothing crashed. */
  readonly flush: Effect.Effect<void>;
}

const noCrashReports: CrashReporter = { report: () => Effect.void, flush: Effect.void };

export const CrashReports = Context.Reference<CrashReporter>(
  "@billet/backend-platform/CrashReports",
  { defaultValue: () => noCrashReports },
);

/** How long a crashed request or call may wait for its report to be sent. */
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
 * Keeps the exception's type and stack, Sentry's own context (runtime, environment, release), the
 * labels and the client's address. Drops the error's message, which can quote the input, and
 * everything else about the request or the person: url, query, headers, cookies, body, any other
 * user field, breadcrumbs, extras.
 *
 * Sentry would otherwise take the address the event was posted from, which is Cloudflare's, so
 * `infer_ip` is `never`: an event outside a request carries no address at all.
 */
export const scrubEvent = (event: ErrorEvent): ErrorEvent => {
  const values = event.exception?.values?.map(({ value: _value, ...exception }) => exception);
  const address = event.user?.ip_address;
  const scrubbed: ErrorEvent = {
    ...event,
    exception: { values: values ?? [] },
    sdk: { ...event.sdk, settings: { infer_ip: "never" } },
  };
  delete scrubbed.request;
  delete scrubbed.user;
  if (typeof address === "string" && address !== "") scrubbed.user = { ip_address: address };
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
  /** Absent when the deploy named none; stacks then stay unsymbolicated. */
  readonly release?: string;
}

/** What a frame's file is renamed to; the upload names each bundle file the same way. */
const sourceMapPrefix = "app:///";

/** `alchemy dev` names its stage after the developer; Sentry gets `local` for it. */
const deployedStages: ReadonlySet<string> = new Set(["dev", "prod"]);

/** Undefined when the stage has no DSN, or one Sentry cannot read. */
export const crashReportsConfig = (env: CrashReportsEnv): CrashReportsConfig | undefined => {
  const dsn = env.SENTRY_WORKER_DSN?.trim() ?? "";
  if (dsn === "") return undefined;
  const components = makeDsn(dsn);
  if (components === undefined) return undefined;
  const release = env.SENTRY_RELEASE?.trim() ?? "";
  return {
    dsn,
    endpoint: getEnvelopeEndpointWithUrlEncodedAuth(components),
    environment: env.STAGE !== undefined && deployedStages.has(env.STAGE) ? env.STAGE : "local",
    ...(release === "" ? {} : { release }),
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
 * outgoing `fetch`: only crashes, scrubbed by `scrubEvent`. Frames are renamed `app:///<file>`,
 * the prefix the deploy uploads the bundle's source maps under for this release
 * (scripts/upload-worker-source-maps.sh), whatever path workerd gives the module.
 */
const makeClient = (
  config: CrashReportsConfig,
  context: Context.Context<HttpClient.HttpClient>,
) => {
  const post = httpTransport(config.endpoint, context);
  const options: ServerRuntimeClientOptions = {
    dsn: config.dsn,
    environment: config.environment,
    ...(config.release === undefined ? {} : { release: config.release }),
    platform: "javascript",
    runtime: { name: "cloudflare" },
    // Sentry collects these by default; a crash report carries none of them.
    dataCollection: {
      userInfo: false,
      cookies: false,
      httpHeaders: false,
      httpBodies: [],
      urlQueryParams: false,
      databaseQueryData: false,
      queues: false,
      stackFrameVariables: false,
      graphQL: { document: false, variables: false },
      genAI: { inputs: false, outputs: false },
      mcp: { inputs: false, outputs: false },
    },
    stackParser: createStackParser(nodeStackLineParser()),
    integrations: [
      dedupeIntegration(),
      eventFiltersIntegration(),
      linkedErrorsIntegration(),
      rewriteFramesIntegration({ prefix: sourceMapPrefix }),
    ],
    maxBreadcrumbs: 0,
    beforeBreadcrumb: () => null,
    beforeSend: scrubEvent,
    transport: (transportOptions) => createTransport(transportOptions, post),
  };
  // Names the SDK in each event, as Sentry's own Cloudflare SDK does.
  applySdkMetadata(options, "cloudflare");
  const client = new ServerRuntimeClient(options);
  client.init();
  return client;
};

/** The span attributes a report keeps: the route template and Cloudflare's ray id. */
const spanLabels: ReadonlyArray<readonly [attribute: string, label: string]> = [
  ["http.route", "route"],
  ["request.id", "request_id"],
];

/**
 * Joins a report to the span that crashed: its trace (and the `trace` line in Workers Logs), the
 * fixed labels it carries and the client's address. Nothing else of the span goes in.
 */
const spanScope = (
  span: Option.Option<Tracer.AnySpan>,
  address: Option.Option<string>,
  labels: CrashLabels,
): SentryScope => {
  const scope = new SentryScope();
  scope.setTags(labels);
  if (Option.isSome(address)) scope.setUser({ ip_address: address.value });
  if (Option.isNone(span)) return scope;
  const { traceId, spanId } = span.value;
  scope.setTags({ trace_id: traceId });
  scope.setPropagationContext({ traceId, parentSpanId: spanId, sampleRand: 1 });
  if (span.value._tag !== "Span") return scope;
  for (const [attribute, label] of spanLabels) {
    const value = span.value.attributes.get(attribute);
    if (typeof value === "string" && labels[label] === undefined) scope.setTag(label, value);
  }
  return scope;
};

/**
 * The reporter for `config`, and Effect's `unhandled failure` reporter beside the log line's: a
 * defect the router turns into a 500 arrives there, labelled from the failed fiber's span.
 */
export const sentryCrashReports = (
  config: CrashReportsConfig,
): Layer.Layer<never, never, HttpClient.HttpClient> =>
  Layer.unwrap(
    Effect.gen(function* () {
      const context = yield* Effect.context<HttpClient.HttpClient>();
      // Made on the first crash, so a request that does not crash builds no client.
      let client: ServerRuntimeClient | undefined;
      const capture = (
        cause: Cause.Cause<unknown>,
        span: Option.Option<Tracer.AnySpan>,
        address: Option.Option<string>,
        labels: CrashLabels,
      ): void => {
        if (Cause.hasInterruptsOnly(cause)) return;
        client ??= makeClient(config, context);
        client.captureException(crashError(cause), undefined, spanScope(span, address, labels));
      };
      const reporter: CrashReporter = {
        report: (cause, labels) =>
          Effect.gen(function* () {
            const span = yield* Effect.option(Effect.currentSpan);
            const address = yield* ClientAddress;
            capture(cause, span, address, labels);
          }),
        flush: Effect.suspend(() => {
          const sending = client;
          if (sending === undefined) return Effect.void;
          return Effect.promise(() => sending.flush(sendTimeoutMs));
        }),
      };
      const unhandled = ErrorReporter.make(({ cause, fiber }) =>
        capture(
          cause,
          Context.getOption(fiber.context, Tracer.ParentSpan),
          Context.get(fiber.context, ClientAddress),
          { where: "unhandled failure" },
        ),
      );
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
