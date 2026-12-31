import { Option, Schema } from "effect";

/**
 * What the site counts, on its server, from the request alone (docs/web-analytics.md). No script
 * runs in the browser for it, so there is no time on page, no exit and no tap that stays on the page.
 */
export const webEventNames = [
  /** A page was served to a person (not a bot, not a prefetch). */
  "WebPageViewed",
  /** A link to the App Store was followed: the site's own redirect, `/go/app-store/`. */
  "WebAppStoreClicked",
] as const;

export const WebEventName = Schema.Literals(webEventNames);
export type WebEventName = typeof WebEventName.Type;

/** A page's path without its query, as the site's router writes it (`/faq/`). */
export const WebPath = Schema.String.check(Schema.isPattern(/^\/[a-z0-9/_.~-]{0,200}$/));

/** Where a link sat on the page (`header`, `end_card`), from the site's own list. */
export const WebPlace = Schema.String.check(Schema.isPattern(/^[a-z0-9._-]{1,40}$/));

/** A host name, never a full address: `www.google.com`. */
export const WebReferrer = Schema.String.check(Schema.isPattern(/^[a-z0-9.-]{1,253}$/));

/**
 * A campaign tag after `tagOf`: lowercase, and anything but letters, digits, `.`, `_` and `-` made
 * a `-`. 40 characters is the App Store's limit for `ct`, and a longer utm tag is cut to it too.
 */
export const WebTag = Schema.String.check(Schema.isPattern(/^[a-z0-9._-]{1,40}$/));

/** Two letters, ISO 3166-1 alpha-2, from Cloudflare's own lookup of the request. */
export const WebCountry = Schema.String.check(Schema.isPattern(/^[A-Z]{2}$/));

/** The kind of device, from the browser's name for itself; never its version or model. */
export const WebDevice = Schema.Literals(["ios", "android", "desktop", "other"]);
export type WebDevice = typeof WebDevice.Type;

export const WebEvent = Schema.Struct({
  name: WebEventName,
  path: WebPath,
  place: Schema.optionalKey(WebPlace),
  referrer: Schema.optionalKey(WebReferrer),
  utmSource: Schema.optionalKey(WebTag),
  utmMedium: Schema.optionalKey(WebTag),
  utmCampaign: Schema.optionalKey(WebTag),
  /** The App Store's campaign token, `ct`, the site was opened with and passes on to the store. */
  campaign: Schema.optionalKey(WebTag),
  country: Schema.optionalKey(WebCountry),
  device: WebDevice,
});
export type WebEvent = typeof WebEvent.Type;

/** The most events one request carries: a page view and a click at most, with room to spare. */
export const maxWebEventsPerRequest = 10;

/** Called by the site's server only, never the app, so it is not among the app's `routes`. */
export const webEventsRoute = { method: "POST", path: "/v1/web/events" } as const;

/** `POST /v1/web/events`. The server answers 204. */
export const ReportWebEventsRequest = Schema.Struct({
  events: Schema.Array(WebEvent).check(Schema.isMaxLength(maxWebEventsPerRequest)),
});
export type ReportWebEventsRequest = typeof ReportWebEventsRequest.Type;

/** What the server reads: the list whole, each event alone, as for the app's events. */
export const ReportWebEventsBody = Schema.Struct({
  events: Schema.Array(Schema.Unknown).check(Schema.isMaxLength(maxWebEventsPerRequest)),
});
export type ReportWebEventsBody = typeof ReportWebEventsBody.Type;

const decodeWebEvent = Schema.decodeUnknownOption(WebEvent);

/** The body's events that keep the schema, and how many were skipped. */
export const acceptedWebEventsOf = (
  body: ReportWebEventsBody,
): { readonly accepted: ReadonlyArray<WebEvent>; readonly skipped: number } => {
  const accepted = body.events.flatMap((raw) => Option.toArray(decodeWebEvent(raw)));
  return { accepted, skipped: body.events.length - accepted.length };
};
