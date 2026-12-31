// Every download CTA reads it.
export const appStoreUrl = "https://apps.apple.com/app/id6832707480";

// Turns on Safari's Smart App Banner; null puts every download button back to "Coming soon".
export const appStoreId: string | null = "6832707480";

export const appStoreLive = appStoreId !== null;

// A link to the App Store from a page: the site's redirect counts the tap and passes the page's `ct`
// on (functions/_middleware.js). `where` names the link's place on the page.
export const appStoreHref = (where: string) => `/go/app-store/?where=${where}`;

// App Store Connect's provider token, which a campaign link needs beside `ct` for App Analytics to
// count its installs. Null until it is copied from App Store Connect › Analytics › Campaigns.
export const appStoreProviderToken: string | null = null;

// The API the site's server sends its counts to (docs/web-analytics.md). Only ourio.app counts.
export const eventsApi = "https://api.ourio.mikitahimpel.com";
export const countedHost = "ourio.app";

// Canonical, Open Graph, sitemap, robots.txt, llms.txt and the Markdown twins all read it.
export const siteUrl = "https://ourio.app";

export const siteTitle = "Ourio: the couples app with a cat you raise together";
export const siteDescription =
  "A free iPhone app for couples. Share a cozy room and a cat named Mochi: pet her, draw or leave a note, and it lands on your partner's Lock Screen.";
