import { Query } from "@effect/ui";
import type { IssuedReviewCode, ReviewStatus } from "@billet/backend-review/review-service";
import { Effect, Schema } from "effect";
import { HttpClient, HttpClientRequest, HttpClientResponse } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

/** Every query that reads the App Review pair; its actions refetch them. */
export const ReviewTag = Query.Tag("review");

/** A code as the Worker lists it: only its last four symbols, never the code. */
export const ReviewCodeView = Schema.Struct({
  lastFour: Schema.String,
  createdAt: Schema.Number,
  createdBy: Schema.String,
  expiresAt: Schema.Number,
  claims: Schema.Number,
  lastClaimedAt: Schema.NullOr(Schema.Number),
  live: Schema.Boolean,
});
export type ReviewCodeView = typeof ReviewCodeView.Type;

export const ReviewAction = Schema.Literals(["issue", "revoke", "wipe"]);
export type ReviewAction = typeof ReviewAction.Type;

export const ReviewChange = Schema.Struct({
  id: Schema.Number,
  at: Schema.Number,
  by: Schema.String,
  action: ReviewAction,
  lastFour: Schema.NullOr(Schema.String),
});
export type ReviewChange = typeof ReviewChange.Type;

/** `GET /admin/api/review`. */
export const ReviewAnswer = Schema.Struct({
  pairId: Schema.NullOr(Schema.String),
  codes: Schema.Array(ReviewCodeView),
  changes: Schema.Array(ReviewChange),
});
export type ReviewAnswer = typeof ReviewAnswer.Type;

export type ReviewDecodes = Decodes<ReviewStatus, ReviewAnswer>;

/** The one answer that carries the whole code; the page shows it until it is dismissed. */
export const IssuedCode = Schema.Struct({
  code: Schema.String,
  lastFour: Schema.String,
  expiresAt: Schema.Number,
});
export type IssuedCode = typeof IssuedCode.Type;

export type IssuedCodeDecodes = Decodes<IssuedReviewCode, IssuedCode>;

export class GetReview extends Query.Service<GetReview>()("admin/GetReview", {
  success: ReviewAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [ReviewTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, "/admin/api/review", ReviewAnswer);
    }),
  );
}

export const IssueOutcome = Schema.Union([
  Schema.TaggedStruct("Issued", { code: IssuedCode }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
export type IssueOutcome = typeof IssueOutcome.Type;

export const ActionOutcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
export type ActionOutcome = typeof ActionOutcome.Type;

const HTTP_CREATED = 201;
const HTTP_NO_CONTENT = 204;
const HTTP_INVALID = 400;

const RefusedBody = Schema.Struct({ message: Schema.String });

/** `POST /admin/api/review/code`: a new code for `days` days; earlier codes stop working. */
export const postIssue = (
  client: HttpClient.HttpClient,
  days: number,
): Effect.Effect<IssueOutcome> =>
  HttpClientRequest.post("/admin/api/review/code").pipe(
    HttpClientRequest.bodyJson({ days }),
    Effect.flatMap((request) => client.execute(request)),
    Effect.flatMap((response): Effect.Effect<IssueOutcome, unknown> => {
      if (response.status === HTTP_CREATED) {
        return HttpClientResponse.schemaBodyJson(IssuedCode)(response).pipe(
          Effect.map((code): IssueOutcome => ({ _tag: "Issued", code })),
        );
      }
      if (response.status === HTTP_INVALID) {
        return HttpClientResponse.schemaBodyJson(RefusedBody)(response).pipe(
          Effect.map(({ message }): IssueOutcome => ({ _tag: "Refused", message })),
        );
      }
      return Effect.succeed({ _tag: "Failed", status: response.status });
    }),
    Effect.orElseSucceed((): IssueOutcome => ({ _tag: "Failed", status: 0 })),
  );

/** `POST /admin/api/review/revoke` or `/wipe`; both answer 204 with no body. */
export const postReviewAction = (
  client: HttpClient.HttpClient,
  action: "revoke" | "wipe",
): Effect.Effect<ActionOutcome> =>
  client.execute(HttpClientRequest.post(`/admin/api/review/${action}`)).pipe(
    Effect.map((response): ActionOutcome =>
      response.status === HTTP_NO_CONTENT
        ? { _tag: "Done" }
        : { _tag: "Failed", status: response.status },
    ),
    Effect.orElseSucceed((): ActionOutcome => ({ _tag: "Failed", status: 0 })),
  );
