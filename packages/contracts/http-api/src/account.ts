import { Schema } from "effect";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";

/** Why the caller's partner is gone. The pair ended, and its cat with it. */
export const PartnerLeftReason = Schema.Literals(["account-deleted"]);
export type PartnerLeftReason = typeof PartnerLeftReason.Type;

export const PartnerLeft = Schema.Struct({ reason: PartnerLeftReason, at: EpochMillis });
export type PartnerLeft = typeof PartnerLeft.Type;

/**
 * How the caller's last pair ended, from their side. A block reads as `partner-unpaired`, so it
 * never shows itself. Newer than `PartnerLeft`, whose reason app 1.0 reads as a closed list.
 */
export const PairEndedReason = Schema.Literals(["partner-unpaired", "partner-deleted-account"]);
export type PairEndedReason = typeof PairEndedReason.Type;

export const PairEnded = Schema.Struct({ reason: PairEndedReason, at: EpochMillis });
export type PairEnded = typeof PairEnded.Type;

const count = Schema.Int.check(Schema.isGreaterThanOrEqualTo(0));

/** What an unpaired caller keeps for their next pair: coins, and pieces, inks and stamps. */
export const KeptShare = Schema.Struct({ coins: count, pieces: count });
export type KeptShare = typeof KeptShare.Type;

/**
 * `linked`: recoverable with Sign in with Apple. Only `GET /v1/account` fills the rest, and only
 * while the caller is unpaired: `partnerLeft` for an account deletion, `pairEnded` for any end
 * the caller didn't make, `kept` when they keep anything.
 */
export const AccountResponse = Schema.Struct({
  userId: UserId,
  linked: Schema.Boolean,
  partnerLeft: Schema.optionalKey(PartnerLeft),
  pairEnded: Schema.optionalKey(PairEnded),
  kept: Schema.optionalKey(KeptShare),
});
export type AccountResponse = typeof AccountResponse.Type;

/**
 * Traded for a token the server revokes, as Apple requires on account deletion. Never stored.
 */
export const AppleAuthorizationCode = Schema.String.check(
  Schema.isNonEmpty(),
  Schema.isMaxLength(1024),
);

export const DeleteAccountRequest = Schema.Struct({
  appleAuthorizationCode: Schema.optionalKey(AppleAuthorizationCode),
});
export type DeleteAccountRequest = typeof DeleteAccountRequest.Type;
