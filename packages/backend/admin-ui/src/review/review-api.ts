import { Query } from "@effect/ui";
import { IssuedReviewCode, ReviewStatus } from "@billet/contracts-admin-api/review";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError, refusalOf, statusOf } from "../ui/admin-client.ts";

/** Every query that reads the App Review pair; its actions refetch them. */
export const ReviewTag = Query.Tag("review");

export class GetReview extends Query.Service<GetReview>()("admin/GetReview", {
  success: ReviewStatus,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [ReviewTag, PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { panel } = yield* AdminClient;
      return () => panel.review.status().pipe(asAdminApiError);
    }),
  );
}

export const IssueOutcome = Schema.Union([
  Schema.TaggedStruct("Issued", { code: IssuedReviewCode }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
export type IssueOutcome = typeof IssueOutcome.Type;

export const ActionOutcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
export type ActionOutcome = typeof ActionOutcome.Type;

/** A new code for `days` days; earlier codes stop working. */
export const postIssue = (days: number): Effect.Effect<IssueOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    const code = yield* panel.review.issue({ payload: { days } });
    return { _tag: "Issued", code } as const;
  }).pipe(
    Effect.catch((error) => {
      const refusal = refusalOf(error);
      return Effect.succeed<IssueOutcome>(
        refusal === undefined
          ? { _tag: "Failed", status: statusOf(error) }
          : { _tag: "Refused", message: refusal },
      );
    }),
  );

export const postReviewAction = (
  action: "revoke" | "wipe",
): Effect.Effect<ActionOutcome, never, AdminClient> =>
  Effect.gen(function* () {
    const { panel } = yield* AdminClient;
    yield* action === "revoke" ? panel.review.revoke() : panel.review.wipe();
    return { _tag: "Done" } as const;
  }).pipe(
    Effect.catch((error) =>
      Effect.succeed<ActionOutcome>({ _tag: "Failed", status: statusOf(error) }),
    ),
  );
