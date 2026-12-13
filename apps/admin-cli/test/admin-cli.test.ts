import { Effect, Layer, Redacted } from "effect";
import { HttpClient, HttpClientResponse } from "effect/http";
import { describe, expect, it } from "vitest";
import { AdminReadApi } from "@billet/contracts-admin-api/admin-read-api";
import { commandsByGroup } from "../src/commands.ts";
import { baseUrlOf, type Credentials, headersOf, makeClient } from "../src/connection.ts";
import { failureText } from "../src/failures.ts";

const serviceToken: Credentials = {
  kind: "service-token",
  id: "client-id",
  secret: Redacted.make("client-secret"),
};
const person: Credentials = { kind: "person", token: "jwt" };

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

  it("reads the agent routes with a service token, and the panel's with a person's login", () => {
    expect(baseUrlOf("admin.example", serviceToken)).toBe("https://admin.example/admin/api/agent");
    expect(baseUrlOf("admin.example", person)).toBe("https://admin.example/admin/api");
    expect(headersOf(serviceToken)).toEqual({
      "cf-access-client-id": "client-id",
      "cf-access-client-secret": "client-secret",
    });
    expect(headersOf(person)).toEqual({ "cf-access-token": "jwt" });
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
        const client = yield* makeClient(
          baseUrlOf("admin.example", serviceToken),
          headersOf(serviceToken),
        );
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
