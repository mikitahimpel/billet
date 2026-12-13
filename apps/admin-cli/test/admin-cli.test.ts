import { ConfigProvider, Effect, Layer, Redacted } from "effect";
import { CliError } from "effect/cli";
import { HttpClient, HttpClientResponse } from "effect/http";
import { ChildProcessSpawner } from "effect/process";
import { describe, expect, it } from "vitest";
import { AdminReadApi } from "@billet/contracts-admin-api/admin-read-api";
import { commandsByGroup } from "../src/commands.ts";
import {
  baseUrlOf,
  credentials,
  type Credentials,
  headersOf,
  makeClient,
} from "../src/connection.ts";
import { failureText } from "../src/failures.ts";

const serviceToken: Credentials = {
  kind: "service-token",
  id: "client-id",
  secret: Redacted.make("client-secret"),
};
const person: Credentials = { kind: "person", token: "jwt" };

type SpawnCall = { args: ReadonlyArray<unknown>; stdout?: unknown; stderr?: unknown };

/** Runs `credentials` against a stand-in cloudflared that prints `tokens` in turn. */
const signInWith = async (tokens: ReadonlyArray<string>, env: Record<string, string> = {}) => {
  const calls: Array<SpawnCall> = [];
  const remaining = [...tokens];
  const notSpawned = () => Effect.die("spawn is not used");
  const spawner = ChildProcessSpawner.ChildProcessSpawner.of({
    ...ChildProcessSpawner.make(notSpawned),
    string: (command) => {
      if (command._tag === "StandardCommand") calls.push({ args: command.args });
      return Effect.succeed(remaining.shift() ?? "");
    },
    exitCode: (command) => {
      if (command._tag === "StandardCommand") {
        const { stdout, stderr } = command.options;
        calls.push({ args: command.args, stdout, stderr });
      }
      return Effect.succeed(ChildProcessSpawner.ExitCode(0));
    },
  });
  const answer = await Effect.runPromise(
    credentials("admin.example").pipe(
      Effect.provideService(ChildProcessSpawner.ChildProcessSpawner, spawner),
      Effect.provide(ConfigProvider.layer(ConfigProvider.fromEnv({ env }))),
      Effect.catch((error) => Effect.succeed(error)),
    ),
  );
  return { calls, answer };
};

const kebab = (name: string) => name.replace(/[A-Z]/g, (letter) => `-${letter.toLowerCase()}`);

describe("billet-admin", () => {
  it("has a command for every endpoint of the read API, and no other", () => {
    const expected = Object.values(AdminReadApi.groups).map((group) => [
      group.identifier,
      Object.keys(group.endpoints).map(kebab),
    ]);
    const actual = Object.entries(commandsByGroup).map(([group, commands]) => [
      group,
      commands.map((command) => command.name),
    ]);
    expect(actual.toSorted()).toEqual(expected.toSorted());
  });

  it("reads the agent routes, with a service token or a person's token for the agents' app", () => {
    expect(baseUrlOf("admin.example")).toBe("https://admin.example/admin/api/agent");
    expect(headersOf(serviceToken)).toEqual({
      "cf-access-client-id": "client-id",
      "cf-access-client-secret": "client-secret",
    });
    expect(headersOf(person)).toEqual({ "cf-access-token": "jwt" });
  });

  it("signs a person in to the agents' app when cloudflared has no token, keeping it quiet", async () => {
    const { calls, answer } = await signInWith(["", "header.payload.signature"]);
    expect(answer).toEqual({ kind: "person", token: "header.payload.signature" });
    const agentApp = "https://admin.example/admin/api/agent";
    expect(calls).toEqual([
      { args: ["access", "token", `-app=${agentApp}`] },
      { args: ["access", "login", agentApp], stdout: "ignore", stderr: "inherit" },
      { args: ["access", "token", `-app=${agentApp}`] },
    ]);
  });

  it("uses a saved token without signing in, and takes a service token before either", async () => {
    const saved = await signInWith(["header.payload.signature"]);
    expect(saved.calls).toHaveLength(1);
    const agent = await signInWith([], { CF_ACCESS_CLIENT_ID: "id", CF_ACCESS_CLIENT_SECRET: "s" });
    expect(agent.answer).toMatchObject({ kind: "service-token", id: "id" });
    expect(agent.calls).toEqual([]);
  });

  it("does not take cloudflared's complaint for a token", async () => {
    const { answer } = await signInWith(["Unable to find token", "still nothing"]);
    expect(answer).toBeInstanceOf(CliError.UserError);
  });

  it("sends a GET under the prefix, with the credentials, and decodes the answer", async () => {
    const seen: Array<{ url: string; method: string; headers: Record<string, string> }> = [];
    const stub = Layer.succeed(
      HttpClient.HttpClient,
      HttpClient.make((request) => {
        seen.push({ url: request.url, method: request.method, headers: { ...request.headers } });
        const body = { changes: [] };
        return Effect.succeed(
          HttpClientResponse.fromWeb(
            request,
            new Response(JSON.stringify(body), { headers: { "content-type": "application/json" } }),
          ),
        );
      }),
    );
    const answer = await Effect.runPromise(
      Effect.gen(function* () {
        const client = yield* makeClient(baseUrlOf("admin.example"), headersOf(serviceToken));
        return yield* client.operations.statusHistory({ query: { limit: 5 } });
      }).pipe(Effect.provide(stub)),
    );
    expect(answer).toEqual({ changes: [] });
    expect(seen).toHaveLength(1);
    expect(seen[0]?.method).toBe("GET");
    expect(seen[0]?.url).toBe("https://admin.example/admin/api/agent/status-history");
    expect(seen[0]?.headers).toMatchObject({
      "cf-access-client-id": "client-id",
      "cf-access-client-secret": "client-secret",
    });
  });

  it("says what went wrong in one sentence", () => {
    expect(failureText({ _tag: "NotFound" })).toBe("Not found.");
    expect(failureText({ _tag: "Refused", message: "The query doesn't fit" })).toBe(
      "The query doesn't fit",
    );
    expect(failureText({ _tag: "HttpClientError", reason: { response: { status: 403 } } })).toMatch(
      /^Cloudflare Access refused the request \(HTTP 403\)/,
    );
    expect(failureText({ _tag: "HttpClientError", reason: {} })).toBe("Can't reach the Worker.");
  });
});
