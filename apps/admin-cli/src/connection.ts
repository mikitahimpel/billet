import { Config, Context, Effect, FileSystem, Layer, Option, Path, Redacted, String } from "effect";
import { CliError } from "effect/cli";
import { FetchHttpClient, HttpClient, HttpClientRequest } from "effect/http";
import { HttpApiClient } from "effect/http-api";
import { ChildProcess, ChildProcessSpawner } from "effect/process";
import {
  AdminReadApi,
  agentApiPrefix,
  panelApiPrefix,
} from "@billet/contracts-admin-api/admin-read-api";

export type AdminReadClient = HttpApiClient.ForApi<typeof AdminReadApi>;

/** Who the request is from, as Cloudflare Access will see it. */
export type Credentials =
  | { readonly kind: "service-token"; readonly id: string; readonly secret: Redacted.Redacted }
  | { readonly kind: "person"; readonly token: string };

const HOST_FILE = ".config/billet/admin.env";
const HOST_PATTERN = /^[A-Za-z0-9.-]+$/;

const userError = (userMessage: string) =>
  new CliError.UserError({ cause: userMessage, userMessage });

const hostFromFile = Effect.gen(function* () {
  const fs = yield* FileSystem.FileSystem;
  const path = yield* Path.Path;
  const home = yield* Config.String("HOME");
  const file = path.join(home, HOST_FILE);
  if (!(yield* fs.exists(file))) return Option.none<string>();
  const lines = (yield* fs.readFileString(file)).split("\n");
  const line = lines.findLast((candidate) => candidate.startsWith("BILLET_ADMIN_HOST="));
  return Option.fromNullishOr(line?.slice("BILLET_ADMIN_HOST=".length).replace(/["' ]/g, ""));
});

/** From `BILLET_ADMIN_HOST`, or the same line in `~/.config/billet/admin.env`. */
export const adminHost = Effect.gen(function* () {
  const fromEnv = yield* Config.option(Config.String("BILLET_ADMIN_HOST"));
  const host = Option.isSome(fromEnv) ? fromEnv : yield* hostFromFile;
  if (Option.isNone(host) || !HOST_PATTERN.test(host.value)) {
    return yield* userError(
      `Set BILLET_ADMIN_HOST to the API's bare host name, here or in ~/${HOST_FILE}.`,
    );
  }
  return host.value;
}).pipe(
  Effect.catchTags({
    ConfigError: () => userError("HOME is not set."),
    PlatformError: () => userError(`Can't read ~/${HOST_FILE}.`),
  }),
);

// A `pass://` reference means `pp run` did not resolve it, so it is no credential.
const resolvedSecret = (name: string) =>
  Config.option(Config.String(name)).pipe(
    Effect.map(Option.filter((value) => value !== "" && !value.startsWith("pass://"))),
  );

const serviceToken = Effect.gen(function* () {
  const id = yield* resolvedSecret("CF_ACCESS_CLIENT_ID");
  const secret = yield* resolvedSecret("CF_ACCESS_CLIENT_SECRET");
  if (Option.isNone(id) || Option.isNone(secret)) return Option.none<Credentials>();
  return Option.some<Credentials>({
    kind: "service-token",
    id: id.value,
    secret: Redacted.make(secret.value),
  });
});

const signInHint = (host: string) =>
  `Sign in to Cloudflare Access first: cloudflared access login https://${host}/admin`;

/** The token `cloudflared access login` saved for the panel. */
const personToken = (host: string) =>
  Effect.gen(function* () {
    const spawner = yield* ChildProcessSpawner.ChildProcessSpawner;
    const output = yield* spawner
      .string(ChildProcess.make("cloudflared", ["access", "token", `-app=https://${host}/admin`]))
      .pipe(Effect.mapError(() => userError(`${signInHint(host)} (needs cloudflared on PATH)`)));
    const token = String.trim(output);
    if (token === "" || token.includes(" ")) return yield* userError(signInHint(host));
    return { kind: "person", token } satisfies Credentials;
  });

/** A service token from the environment (agents), else the person's `cloudflared` login. */
export const credentials = (host: string) =>
  Effect.gen(function* () {
    const token = yield* serviceToken;
    return Option.isSome(token) ? token.value : yield* personToken(host);
  }).pipe(
    Effect.catchTag("ConfigError", () =>
      userError("The service token in the environment is unreadable."),
    ),
  );

/** Service tokens may only read the agent routes; a person reads the panel's own. */
export const baseUrlOf = (host: string, credentials: Credentials) =>
  `https://${host}${credentials.kind === "service-token" ? agentApiPrefix : panelApiPrefix}`;

export const headersOf = (credentials: Credentials): Record<string, string> => {
  switch (credentials.kind) {
    case "service-token":
      return {
        "cf-access-client-id": credentials.id,
        "cf-access-client-secret": Redacted.value(credentials.secret),
      };
    case "person":
      return { "cf-access-token": credentials.token };
  }
};

// Access answers an unknown caller with a redirect to its login page; following it would hide that.
const fetchWithoutRedirects = FetchHttpClient.layer.pipe(
  Layer.provide(Layer.succeed(FetchHttpClient.RequestInit, { redirect: "manual" })),
);

export const makeClient = (baseUrl: string, headers: Record<string, string>) =>
  HttpApiClient.make(AdminReadApi, {
    transformClient: (client) =>
      client.pipe(
        HttpClient.mapRequest((request) =>
          request.pipe(
            HttpClientRequest.prependUrl(baseUrl),
            HttpClientRequest.setHeaders(headers),
          ),
        ),
      ),
  });

/** Connects on first use, so `--help` never asks for credentials. */
export class AdminConnection extends Context.Service<
  AdminConnection,
  { readonly client: Effect.Effect<AdminReadClient, CliError.UserError> }
>()("@billet/admin-cli/AdminConnection") {
  static readonly layer = Layer.effect(
    AdminConnection,
    Effect.gen(function* () {
      const context = yield* Effect.context<
        FileSystem.FileSystem | Path.Path | ChildProcessSpawner.ChildProcessSpawner
      >();
      const connect = Effect.gen(function* () {
        const host = yield* adminHost;
        const who = yield* credentials(host);
        return yield* makeClient(baseUrlOf(host, who), headersOf(who));
      }).pipe(Effect.provide(fetchWithoutRedirects), Effect.provideContext(context));
      return { client: yield* Effect.cached(connect) };
    }),
  );
}
