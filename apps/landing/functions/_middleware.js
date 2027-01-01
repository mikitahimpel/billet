// Runs before every static file: the retired host sent to ourio.app and www to the bare domain, Markdown twins by
// Accept and Link (negotiate.mjs), and the pages.dev hosts kept out of search so only the custom domain is indexed.
// Assets under /_astro/ and the /ios redirect (ios.js) pass through untouched. A page served as HTML is counted, and
// /go/app-store/ counts a tap and sends it on to the App Store (docs/web-analytics.md).

import {
  appStoreClickOf,
  appStoreUrlOf,
  isCounted,
  pageViewOf,
  sendWebEvents,
} from "@billet/contracts-web-events/web-tracker";
import { serveWithMarkdown } from "../scripts/ai/negotiate.mjs";
import { appStoreProviderToken, appStoreUrl, countedHost, eventsApi } from "../src/config.ts";

// The landing's first domain. The 1.0 and 1.1.0 App Store listings still link to it, and search
// engines and AI crawlers should index ourio.app only.
const RETIRED_HOST = "ourio.mikitahimpel.com";
const CANONICAL_HOST = "ourio.app";

export async function onRequest(context) {
  const url = new URL(context.request.url);
  if (url.hostname === RETIRED_HOST) {
    url.hostname = CANONICAL_HOST;
    return Response.redirect(url, 301);
  }
  if (url.hostname.startsWith("www.")) {
    url.hostname = url.hostname.slice(4);
    return Response.redirect(url, 301);
  }
  if (url.pathname.startsWith("/_astro/")) return context.next();
  if (url.pathname === "/ios" || url.pathname === "/ios/") return context.next();
  if (url.pathname === "/go/app-store" || url.pathname === "/go/app-store/")
    return toAppStore(context);
  const response = await serveWithMarkdown(context.request, (r) => context.env.ASSETS.fetch(r));
  countPage(context, response);
  if (!url.hostname.endsWith(".pages.dev")) return response;
  const hidden = new Response(response.body, response);
  hidden.headers.set("x-robots-tag", "noindex");
  return hidden;
}

const requestOf = (request) => ({
  url: request.url,
  method: request.method,
  headers: request.headers,
  country: request.cf?.country,
});

// Sent after the response, so a count adds no wait. Only a page a person opened counts: HTML (not its
// Markdown twin), found, on ourio.app, with no Do Not Track or Global Privacy Control.
function countPage(context, response) {
  const request = requestOf(context.request);
  const html = (response.headers.get("content-type") ?? "").startsWith("text/html");
  if (response.status !== 200 || !html || !isCounted(request, countedHost)) return;
  context.waitUntil(sendWebEvents(eventsApi, [pageViewOf(request, countedHost)]));
}

// The page's `ct` comes from the page the tap was on (its Referer) and goes on to the App Store.
function toAppStore(context) {
  const request = requestOf(context.request);
  const where = new URL(request.url).searchParams.get("where") ?? "unknown";
  const click = appStoreClickOf(request, countedHost, where);
  if (isCounted(request, countedHost)) context.waitUntil(sendWebEvents(eventsApi, [click]));
  const listing = appStoreUrlOf(appStoreUrl, click.campaign, appStoreProviderToken);
  return new Response(null, {
    status: 302,
    headers: { location: listing, "cache-control": "no-store" },
  });
}
