import {
  captureException,
  dedupeIntegration,
  type CloudflareOptions,
  type ErrorEvent,
  eventFiltersIntegration,
  instrumentDurableObjectWithSentry,
  isEnabled,
  linkedErrorsIntegration,
  withScope,
  withSentry,
} from "@sentry/cloudflare";
import type { DurableObject } from "cloudflare:workers";
import { Cause, Context, Effect, ErrorReporter, Option } from "effect";

/**
 * Crash reports to Sentry (docs/observability.md#crash-reports). The Worker and its Durable
 * Objects are wrapped once (`withCrashReports`, `roomWithCrashReports`), which gives each
 * invocation a Sentry client and sends what it captured before the invocation ends. Without
 * `SENTRY_DSN` there is no client and nothing is captured or sent.
 */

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

const capture = (error: Error, labels: CrashLabels): void => {
  // No client in this invocation: the stage has no DSN.
  if (!isEnabled()) return;
  withScope((scope) => {
    scope.setTags(labels);
    captureException(error);
  });
};

/** Joins a report to its `trace` line in Workers Logs. */
const traceLabel = Effect.currentSpan.pipe(
  Effect.option,
  Effect.map(Option.match({ onNone: () => ({}), onSome: (span) => ({ trace_id: span.traceId }) })),
);

export const sentryCrashReports: CrashReporter = {
  report: (cause, labels) =>
    Cause.hasInterruptsOnly(cause)
      ? Effect.void
      : traceLabel.pipe(
          Effect.flatMap((trace) =>
            Effect.sync(() => capture(crashError(cause), { ...labels, ...trace })),
          ),
        ),
};

/** Effect's `unhandled failure`: a defect that reached a runtime with no handler for it. */
export const sentryErrorReporter = ErrorReporter.make(({ cause, error }) => {
  if (Cause.hasInterruptsOnly(cause)) return;
  capture(error, { where: "unhandled failure" });
});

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

export interface CrashReportsEnv {
  /** The Sentry project's DSN. Absent or empty: no crash reports. */
  readonly SENTRY_DSN?: string;
  readonly STAGE?: string;
}

/**
 * No tracing, logs or breadcrumbs, and none of the default integrations that read the request
 * (`requestData`), the console or outgoing `fetch`: only crashes, scrubbed by `scrubEvent`.
 */
export const sentryOptions = (
  env: CrashReportsEnv,
  send: typeof fetch = (input, init) => fetch(input, init),
): CloudflareOptions | undefined => {
  const dsn = env.SENTRY_DSN?.trim() ?? "";
  if (dsn === "") return undefined;
  return {
    dsn,
    environment: env.STAGE || "local",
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
    defaultIntegrations: [
      dedupeIntegration(),
      eventFiltersIntegration(),
      linkedErrorsIntegration(),
    ],
    maxBreadcrumbs: 0,
    beforeBreadcrumb: () => null,
    beforeSend: scrubEvent,
    transportOptions: { fetch: send },
  };
};

/** `send` posts the reports to Sentry; tests pass their own. */
export const withCrashReports = <Env extends CrashReportsEnv>(
  handler: ExportedHandler<Env>,
  send?: typeof fetch,
): ExportedHandler<Env> =>
  withSentry<Env, unknown, unknown, ExportedHandler<Env>>(
    (env) => sentryOptions(env, send),
    handler,
  );

/** A room whose `env` is the Worker's, so it can read the DSN. */
type Room = new (state: DurableObjectState, env: CrashReportsEnv) => DurableObject<CrashReportsEnv>;

export const roomWithCrashReports = <R extends Room>(room: R): R =>
  instrumentDurableObjectWithSentry(
    // Sentry's callback cannot return nothing; without a DSN its client sends nothing.
    (env: CrashReportsEnv) => sentryOptions(env) ?? { dsn: undefined },
    room,
  );
