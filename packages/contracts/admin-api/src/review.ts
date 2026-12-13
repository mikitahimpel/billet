import { Schema } from "effect";
import { EpochMillis, ReviewCode, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";

/** The longest a code may last. */
export const reviewCodeMaxDays = 30;

/** Never the code itself, only its last four symbols. */
export const ReviewCodeView = Schema.Struct({
  lastFour: Schema.String,
  createdAt: EpochMillis,
  createdBy: Schema.String,
  expiresAt: EpochMillis,
  revokedAt: Schema.NullOr(EpochMillis),
  claims: Schema.Number,
  lastClaimedAt: Schema.NullOr(EpochMillis),
  live: Schema.Boolean,
});
export type ReviewCodeView = typeof ReviewCodeView.Type;

export const ReviewChange = Schema.Struct({
  id: Schema.Int,
  at: EpochMillis,
  by: Schema.String,
  action: Schema.Literals(["issue", "revoke", "wipe"]),
  lastFour: Schema.NullOr(Schema.String),
});
export type ReviewChange = typeof ReviewChange.Type;

export const ReviewStatus = Schema.Struct({
  partner: Schema.NullOr(UserId),
  /** The pair the partner is in, if a reviewer claimed a code since the last wipe. */
  pairId: Schema.NullOr(PairId),
  codes: Schema.Array(ReviewCodeView),
  changes: Schema.Array(ReviewChange),
}).annotate({ identifier: "ReviewStatus" });
export type ReviewStatus = typeof ReviewStatus.Type;

export const IssueReviewCode = Schema.Struct({
  days: Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: reviewCodeMaxDays })),
});
export type IssueReviewCode = typeof IssueReviewCode.Type;

/** Shown once, to the admin who made it. */
export const IssuedReviewCode = Schema.Struct({
  code: ReviewCode,
  lastFour: Schema.String,
  expiresAt: EpochMillis,
}).annotate({ identifier: "IssuedReviewCode" });
export type IssuedReviewCode = typeof IssuedReviewCode.Type;
