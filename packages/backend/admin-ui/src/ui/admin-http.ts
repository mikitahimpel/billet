import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";

/** Any answer but the one expected: the page says "couldn't load" and never shows the body. */
export class AdminApiError extends Schema.TaggedError<AdminApiError>()("AdminApiError", {
  status: Schema.Number,
}) {}

/** The value with every `null` object field removed. The Worker writes an absent field as `null`
 * (`respondJson`), which a Schema with `optional` fields, such as `AppStatus`, refuses. */
export const dropNulls = (value: unknown): unknown => {
  if (Array.isArray(value)) return value.map(dropNulls);
  if (typeof value !== "object" || value === null) return value;
  return Object.fromEntries(
    Object.entries(value)
      .filter(([, field]) => field !== null)
      .map(([key, field]) => [key, dropNulls(field)]),
  );
};

/** `GET` a panel route and decode it; a network failure is status 0. */
export const getJson = <S extends Schema.Codec<unknown, unknown, never, never>>(
  client: HttpClient.HttpClient,
  path: string,
  schema: S,
  options: { readonly nullsAsAbsent?: boolean } = {},
): Effect.Effect<S["Type"], AdminApiError> =>
  Effect.gen(function* () {
    const response = yield* client.get(path);
    if (response.status !== 200) return yield* new AdminApiError({ status: response.status });
    if (options.nullsAsAbsent !== true) {
      return yield* HttpClientResponse.schemaBodyJson(schema)(response);
    }
    const body = yield* response.json;
    return yield* Schema.decodeUnknownEffect(schema)(dropNulls(body));
  }).pipe(
    Effect.catchTags({
      HttpClientError: () => Effect.fail(new AdminApiError({ status: 0 })),
      SchemaError: () => Effect.fail(new AdminApiError({ status: 200 })),
    }),
  );

/** `PUT` JSON to a panel route; the caller reads the status, since 400 and 409 carry meaning. */
export const putJson = (client: HttpClient.HttpClient, path: string, body: unknown) =>
  HttpClientRequest.put(path).pipe(
    HttpClientRequest.bodyJson(body),
    Effect.flatMap((request) => client.execute(request)),
  );

const NO_ANSWER = 0;
const HTTP_FORBIDDEN = 403;
const HTTP_NOT_FOUND = 404;
const HTTP_UNAVAILABLE = 503;

/** Why a write failed, by the Worker's status, for a write that changed nothing. */
export const writeFailureText = (status: number): string => {
  switch (status) {
    case NO_ANSWER:
      return "Can't reach the server. Nothing changed; try again.";
    case HTTP_FORBIDDEN:
      return "Not authorised through Cloudflare Access. Sign in again; nothing changed.";
    case HTTP_NOT_FOUND:
      return "Not found. Nothing changed.";
    case HTTP_UNAVAILABLE:
      return "The server couldn't read its data (D1 may be down). Nothing changed; try again in a minute.";
    default:
      return `The Worker refused it (HTTP ${status}). Nothing changed.`;
  }
};
