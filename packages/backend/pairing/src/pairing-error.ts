import { Data } from "effect";
import type { InviteRefusal } from "@billet/contracts-http-api/invite";

/** A code that can't be claimed, and why, as far as the claimer may know. */
export class InvalidInvite extends Data.TaggedError("InvalidInvite")<{
  readonly reason: InviteRefusal;
}> {}

/** The caller already has a partner, and has to unpair first. */
export class AlreadyPaired extends Data.TaggedError("AlreadyPaired") {}

export class NotPaired extends Data.TaggedError("NotPaired") {}

/** A dependency failed, so nothing changed. The client can retry; `reason` is a fixed label. */
export class PairingUnavailable extends Data.TaggedError("PairingUnavailable")<{
  readonly reason: string;
  /** What failed underneath, for the one log line at the edge. Never sent to the client. */
  readonly cause?: unknown;
}> {}
