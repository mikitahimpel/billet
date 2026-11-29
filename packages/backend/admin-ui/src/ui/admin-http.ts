import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";

/** Any answer but the one expected: the page says "couldn't load" and never shows the body. */
export class AdminApiError extends Schema.TaggedError<AdminApiError>()("AdminApiError", {
  status: Schema.Number,
}) {}

/** `GET` a panel route and decode it; a network failure is status 0. */
export const getJson = <S extends Schema.Codec<unknown, unknown, never, never>>(
  client: HttpClient.HttpClient,
  path: string,
  schema: S,
): Effect.Effect<S["Type"], AdminApiError> =>
  Effect.gen(function* () {
    const response = yield* client.get(path);
    if (response.status !== 200) return yield* new AdminApiError({ status: response.status });
    return yield* HttpClientResponse.schemaBodyJson(schema)(response);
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
