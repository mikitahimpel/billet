// Runs before every static file: the retired host sent to ourio.app and www to the bare domain, Markdown twins by
// Accept and Link (negotiate.mjs), and the pages.dev hosts kept out of search so only the custom domain is indexed.
// Assets under /_astro/ and the /ios redirect (ios.js) pass through untouched.

import { serveWithMarkdown } from "../scripts/ai/negotiate.mjs";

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
  const response = await serveWithMarkdown(context.request, (r) => context.env.ASSETS.fetch(r));
  if (!url.hostname.endsWith(".pages.dev")) return response;
  const hidden = new Response(response.body, response);
  hidden.headers.set("x-robots-tag", "noindex");
  return hidden;
}
