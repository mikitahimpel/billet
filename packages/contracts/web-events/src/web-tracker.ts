import {
  type ReportWebEventsRequest,
  type WebDevice,
  type WebEvent,
  type WebEventName,
  webEventsRoute,
} from "./web-event.ts";

/**
 * What a Pages Function sees of a request. The site counts on its server from the request the
 * browser sent to open the page (docs/web-analytics.md): no script, no cookie, no storage and no
 * fingerprint. The browser's name only tells a bot and the kind of device and is never sent; the
 * IP address is never read.
 */
export interface WebRequest {
  readonly url: string;
  readonly method: string;
  readonly headers: { readonly get: (name: string) => string | null };
  /** `request.cf.country`, Cloudflare's lookup; absent in tests and local runs. */
  readonly country?: string | undefined;
}

/** The App Store's limit on `ct`; a utm tag is cut to the same length. */
const maxTagLength = 40;

/** Crawlers, link previews and scripts, by their own names; they never count as a visit. */
const robotAgent =
  /bot|crawl|spider|slurp|preview|monitor|headless|lighthouse|curl|wget|python|http-?client|java\/|go-http|facebookexternalhit|embedly|whatsapp|telegram|discord|slack/i;

/** Do Not Track and Global Privacy Control: a visitor who sends either is not counted at all. */
export const refusesTracking = (request: WebRequest): boolean =>
  request.headers.get("dnt") === "1" || request.headers.get("sec-gpc") === "1";

/** A page fetched ahead by the browser, not opened: Chrome's `Sec-Purpose`, Safari's `Purpose`. */
const isPrefetch = (request: WebRequest): boolean => {
  const purpose = request.headers.get("sec-purpose") ?? request.headers.get("purpose") ?? "";
  return purpose.includes("prefetch") || purpose.includes("prerender");
};

const isRobot = (request: WebRequest): boolean => {
  const agent = request.headers.get("user-agent") ?? "";
  return agent === "" || robotAgent.test(agent);
};

/** Whether this request is counted: on the site's own host, a GET, from a person who allows it. */
export const isCounted = (request: WebRequest, siteHost: string): boolean => {
  const url = new URL(request.url);
  if (url.hostname !== siteHost) return false;
  if (request.method !== "GET") return false;
  // The owner's own visits: `?notrack=1`, set by the opt-out page, never reaches a count.
  if (url.searchParams.get("notrack") === "1") return false;
  return !refusesTracking(request) && !isPrefetch(request) && !isRobot(request);
};

/** A campaign tag as `WebTag` takes it, or nothing when none is left. */
export const tagOf = (raw: string | null): string | undefined => {
  if (raw === null) return undefined;
  const tag = raw
    .toLowerCase()
    .replace(/[^a-z0-9._-]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, maxTagLength);
  return tag === "" ? undefined : tag;
};

/** The host of another site the visitor came from; nothing for the site itself or no header. */
export const referrerOf = (referer: string | null, siteHost: string): string | undefined => {
  if (referer === null || !URL.canParse(referer)) return undefined;
  const url = new URL(referer);
  if (url.protocol !== "https:" && url.protocol !== "http:") return undefined;
  const host = url.hostname.toLowerCase();
  if (host === siteHost || host.endsWith(`.${siteHost}`)) return undefined;
  return /^[a-z0-9.-]{1,253}$/.test(host) ? host : undefined;
};

export const deviceOf = (agent: string): WebDevice => {
  if (/iPhone|iPad|iPod/.test(agent)) return "ios";
  if (/Android/.test(agent)) return "android";
  if (/Windows|Macintosh|Linux|CrOS/.test(agent)) return "desktop";
  return "other";
};

/** The utm tags and the App Store token a page was opened with. */
export const campaignOf = (url: URL) => ({
  utmSource: tagOf(url.searchParams.get("utm_source")),
  utmMedium: tagOf(url.searchParams.get("utm_medium")),
  utmCampaign: tagOf(url.searchParams.get("utm_campaign")),
  campaign: tagOf(url.searchParams.get("ct")),
});

/** A path as `WebPath` takes it: lowercase, anything unexpected dropped. */
const pathOf = (url: URL): string => {
  const path = url.pathname.toLowerCase().replace(/[^a-z0-9/_.~-]/g, "");
  return path.slice(0, 201);
};

const countryOf = (request: WebRequest): string | undefined =>
  request.country !== undefined && /^[A-Z]{2}$/.test(request.country) ? request.country : undefined;

/** Leaves out every field with no value, as the schema's optional keys expect. */
const withoutEmpty = (event: Record<string, string | undefined>) =>
  Object.fromEntries(Object.entries(event).filter(([, value]) => value !== undefined));

const eventOf = (
  name: WebEventName,
  request: WebRequest,
  page: URL,
  fields: { readonly place?: string; readonly referrer?: string | undefined },
): WebEvent =>
  withoutEmpty({
    name,
    path: pathOf(page),
    place: fields.place,
    referrer: fields.referrer,
    ...campaignOf(page),
    country: countryOf(request),
    device: deviceOf(request.headers.get("user-agent") ?? ""),
  }) as WebEvent;

/** A page served: where the visitor came from and the tags in its address. */
export const pageViewOf = (request: WebRequest, siteHost: string): WebEvent =>
  eventOf("WebPageViewed", request, new URL(request.url), {
    referrer: referrerOf(request.headers.get("referer"), siteHost),
  });

/**
 * A tap on an App Store link, which goes through the site's redirect. The page it was on is the
 * `Referer` (the browser sends a same-site page's full address), and its tags are that page's.
 */
export const appStoreClickOf = (request: WebRequest, siteHost: string, place: string): WebEvent => {
  const referer = request.headers.get("referer");
  const fromSite =
    referer !== null && URL.canParse(referer) && new URL(referer).hostname === siteHost;
  const page = fromSite ? new URL(referer) : new URL(request.url);
  return eventOf("WebAppStoreClicked", request, page, { place: tagOf(place) ?? "unknown" });
};

/**
 * The App Store address with the campaign carried over. App Store Connect counts a link's
 * installs by its `ct` only when the provider token `pt` is in it too.
 */
export const appStoreUrlOf = (
  listing: string,
  campaign: string | undefined,
  providerToken: string | null,
): string => {
  if (campaign === undefined || providerToken === null) return listing;
  const url = new URL(listing);
  url.searchParams.set("pt", providerToken);
  url.searchParams.set("ct", campaign);
  return url.toString();
};

/** Sends the events to the API; a failure is dropped, since a count is never worth a retry. */
export const sendWebEvents = async (
  api: string,
  events: ReadonlyArray<WebEvent>,
  send: typeof fetch = fetch,
): Promise<void> => {
  if (events.length === 0) return;
  const body: ReportWebEventsRequest = { events };
  try {
    await send(`${api}${webEventsRoute.path}`, {
      method: webEventsRoute.method,
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
    });
  } catch {
    return;
  }
};
