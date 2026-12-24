import { Schema } from "effect";
import { EpochMillis, InviteCode, ReviewCode } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";

/** `expiresAt` is when the server stops accepting `code`. */
export const CreateInviteResponse = Schema.Struct({ code: InviteCode, expiresAt: EpochMillis });
export type CreateInviteResponse = typeof CreateInviteResponse.Type;

export const ClaimInviteRequest = Schema.Struct({ code: InviteCode });
export type ClaimInviteRequest = typeof ClaimInviteRequest.Type;

/** `POST /v1/review/claim`: the same body as an invite claim, with the longer review code. */
export const ClaimReviewCodeRequest = Schema.Struct({ code: ReviewCode });
export type ClaimReviewCodeRequest = typeof ClaimReviewCodeRequest.Type;

/**
 * Why a claim was refused. `unknown` covers a wrong, used or replaced code; `blocked` is told
 * only to the one who blocked, so a block never reveals itself to the blocked partner.
 */
export const InviteRefusal = Schema.Literals(["unknown", "expired", "own-code", "blocked"]);
export type InviteRefusal = typeof InviteRefusal.Type;

export const ClaimInviteResponse = Schema.Struct({ pairId: PairId });
export type ClaimInviteResponse = typeof ClaimInviteResponse.Type;
