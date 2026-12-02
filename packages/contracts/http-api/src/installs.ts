import { Schema } from "effect";
import { EventDetail } from "@billet/contracts-domain/metrics";

/** How the first launch began, as far as the app can tell: an invite link (opened, or found on
 * the clipboard), another link to the app, or neither. */
export const InstallReferrer = Schema.Literals(["invite-link", "link", "direct"]);
export type InstallReferrer = typeof InstallReferrer.Type;

/** Lowercase, as the phone writes it. */
export const InstallId = Schema.String.check(
  Schema.isPattern(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/),
);
export type InstallId = typeof InstallId.Type;

/**
 * `AppFirstLaunched`: an install's first launch, before any account, so there is no session.
 * Anonymous: the id is random, made for this install and never sent with anything else, so it
 * only keeps a retried report from counting twice. The server answers 204.
 */
export const InstallReport = Schema.Struct({
  installId: InstallId,
  referrer: InstallReferrer,
  /** The `ct` or `utm_campaign` of the link that opened the first launch, when it had one. The
   * App Store's own campaign token never reaches the app. */
  campaign: Schema.optionalKey(EventDetail),
  /** The App Store storefront's country, ISO 3166-1 alpha-3 (`FRA`). */
  storefront: Schema.optionalKey(Schema.String.check(Schema.isPattern(/^[A-Z]{3}$/))),
});
export type InstallReport = typeof InstallReport.Type;
