# Web analytics

The site (`apps/landing`, ourio.app) counts its own visits on its server, into Basin, next to the
app's events. No script runs in the browser for it, nothing is stored on the visitor's device, and
nothing in a row can join two visits. The consent question below decided this shape.

## What is counted

| Event | When | Where it is made |
| --- | --- | --- |
| `WebPageViewed` | A page is served as HTML with status 200 | `functions/_middleware.js` |
| `WebAppStoreClicked` | A tap on an App Store button: every button links to `/go/app-store/?where=<place>`, which counts and redirects | `functions/_middleware.js`, and `functions/ios.js` for the profile link `/ios` |

The invite link's page (`/i/<code>`) is served by the API and counted there as
`InviteLinkOpened` with detail `web` ([analytics.md](analytics.md)).

Each row (`analytics.web_events`, stream `WebEventStream` in `alchemy.run.ts`) holds:

| Column | What |
| --- | --- |
| `path` | The page, without its query (`/faq/`) |
| `place` | For a tap, where the button was (`header`, `footer`, `end_card`, `ios`) |
| `referrer` | The other site's host only (`www.google.com`); empty for the site's own pages |
| `utm_source`, `utm_medium`, `utm_campaign` | The page address's tags, lowercased, cut to 40 characters |
| `campaign` | The App Store campaign token `ct` from the page's address |
| `country` | Cloudflare's two-letter country of the request |
| `device` | `ios`, `android`, `desktop` or `other`, from the browser's name |
| `invite` | Empty; kept for counting an invite link's visit on the site |

Not counted: time on page, leaving the page, taps that stay on the page, scrolling. These need a
script in the browser (see below). Not kept: the IP address (never read), the browser's name (read
only to tell bots and the kind of device), any id, cookie or hash of the visitor.

Not counted at all:

- a browser that sends `DNT: 1` or `Sec-GPC: 1`;
- bots, link previews and scripts, by their user agent, and an empty one;
- prefetches and prerenders (`Sec-Purpose`, `Purpose`);
- any host but ourio.app (the pages.dev staging and previews);
- `?notrack=1`, the owner's opt-out.

## The pieces

- `@billet/contracts-web-events` (`packages/contracts/web-events`): `web-event.ts` is the schema of
  an event and of `POST /v1/web/events`; `web-tracker.ts` turns a request into an event, decides
  whether it counts, and sends.
- The site's Pages Functions call it: `countPage` and `toAppStore` in `_middleware.js`. A page needs
  nothing: an App Store link is `appStoreHref(where)` from `src/config.ts`. The count is sent with
  `waitUntil`, after the response.
- The API (`metrics-routes.ts`) takes `POST /v1/web/events` (`webEventsRoute`; not in the app's `routes`) with no session: up to 10 events, each
  checked against the schema alone (a bad one is skipped, the rest kept), written to Basin by
  `WebEventStore`. The rate limit group `web` allows 600 a minute: every request comes from
  Cloudflare's own addresses, so this is a ceiling for the whole site, not per visitor.
- The App Store redirect passes the page's `ct` on with the provider token `pt`, which App Store
  Connect needs to count a campaign's installs. `appStoreProviderToken` in `src/config.ts` is null
  until it is copied from App Store Connect; until then the listing opens without a campaign.

Umami and Google Analytics still run as before ([landing.md](landing.md)); see the open risk below.

## Why no consent banner

Article 5(3) of the ePrivacy Directive (2002/58/EC) requires consent before "the storing of
information, or the gaining of access to information already stored, in the terminal equipment" of
a user, unless it is strictly necessary for a service the user asked for. National laws carry it:
Poland's Prawo komunikacji elektronicznej art. 399, Germany's §25 TDDDG, France's art. 82 of the
Loi Informatique et Libertés.

- A tracker in the browser is in scope. The EDPB's Guidelines 2/2023 (v2.0, adopted 7 October 2024)
  read "gaining of access" broadly: JavaScript that has the browser send information back, as a
  tracking pixel or an analytics beacon does, "clearly falls within the scope of Article 5(3)",
  whether or not it uses cookies or local storage. A beacon kept in memory changes nothing: the
  access is the script's instruction to send.
- First-party analytics is not exempt. The Article 29 Working Party (Opinion 04/2012, WP194) found
  that analytics is not "strictly necessary" and fits neither exemption, though it called it
  unlikely to be a privacy risk. The EU's exemption for audience measurement is only a proposal (the
  Digital Omnibus, November 2025), not law. France's CNIL exempts audience measurement that meets
  its conditions, but that holds in France only; Germany's TDDDG has no such exemption.
- localStorage is storage in the terminal equipment, so a queue there needs consent too.

So a script tracker would need a banner for visitors in the EEA, the UK and Switzerland. Counting on
the server from the request the browser sends to open a page does not: the site gives the browser no
instruction to send anything, stores nothing, and reads nothing from the device beyond the request
itself. The EDPB's guidelines put an instruction from the site at the heart of the test (their
sections on URL and pixel tracking, and on IP-only tracking when the site has the device send its
address for tracking). The request for a page or a redirect is what the visitor asked for.

GDPR still applies to the request itself. Nothing personal is kept: no address, no id, no hash, so
a row is not personal data, and the processing to make it lasts the request. The privacy pages say
it ([privacy.md](privacy.md), [legal/privacy-policy.md](legal/privacy-policy.md), the site's
`/privacy/`), and DNT and GPC are honoured as a refusal.

### Open risk: Umami

The site's Umami script (`src/components/analytics.astro`) runs for every visitor, EEA included, and
sends page views and taps from the browser: by Guidelines 2/2023 that is in scope of Article 5(3)
without consent. Google Analytics is already kept out of the EEA by time zone. Moving Umami to the
same rule, or dropping it now that the server counts, is the owner's call.

### Sources

- EDPB, Guidelines 2/2023 on Technical Scope of Art. 5(3) of ePrivacy Directive, v2.0, 7 October 2024:
  https://www.edpb.europa.eu/system/files/2024-10/edpb_guidelines_202302_technical_scope_art_53_eprivacydirective_v2_en_0.pdf
- Article 29 Working Party, Opinion 04/2012 on Cookie Consent Exemption (WP194):
  https://ec.europa.eu/justice/article-29/documentation/opinion-recommendation/files/2012/wp194_en.pdf
- CNIL, audience measurement exempt from consent:
  https://www.cnil.fr/fr/cookies-et-autres-traceurs/regles/cookies-solutions-pour-les-outils-de-mesure-daudience
- European Commission, Digital Omnibus proposal (19 November 2025):
  https://digital-strategy.ec.europa.eu/en/library/digital-omnibus-regulation-proposal
- Germany, §25 TDDDG: https://www.gesetze-im-internet.de/ttdsg/__25.html

This is the team's reading, not legal advice.
