import { Schema } from "effect";
import { EpochMillis, NoteId, UserId } from "@billet/contracts-domain/ids";
import { DisplayName } from "./pair.ts";

/** One person the caller blocked. `displayName` is the one they set, when they did. */
export const BlockedPerson = Schema.Struct({
  userId: UserId,
  displayName: Schema.optionalKey(DisplayName),
  at: EpochMillis,
});
export type BlockedPerson = typeof BlockedPerson.Type;

/** `GET /v1/blocks`, newest first. */
export const BlockedResponse = Schema.Struct({ blocked: Schema.Array(BlockedPerson) });
export type BlockedResponse = typeof BlockedResponse.Type;

/** Why the caller reports their partner. A closed list, so the admin can count them. */
export const ReportReason = Schema.Literals([
  "harassment",
  "inappropriate",
  "unsafe",
  "spam",
  "other",
]);
export type ReportReason = typeof ReportReason.Type;

/** `POST /v1/pair/report`: the pair stays. `noteId` names the note or photo it is about. */
export const ReportPartnerRequest = Schema.Struct({
  reason: ReportReason,
  noteId: Schema.optionalKey(NoteId),
  details: Schema.optionalKey(Schema.String.check(Schema.isNonEmpty(), Schema.isMaxLength(500))),
});
export type ReportPartnerRequest = typeof ReportPartnerRequest.Type;
