# Titles from a free source

**Status:** the owner decided on 2026-12-04 not to pay TMDB for a commercial agreement. The To watch
list and Pick tonight stay in the app, and Ourio Plus will be sold. Charging for an app that
integrates TMDB is commercial use under TMDB's API terms (2.A), so before the first sale the titles
must come from a source that is free for commercial use. This page lists where TMDB and JustWatch
data is used, compares the free sources, describes the Wikidata source behind the `titles-free`
flag, and gives the checklist for the switch-over.

**The short version.** Titles, years, genres, runtimes, season counts and a popularity order come
from Wikidata, whose data is CC0. Items are found by the TMDB numbers that Wikidata itself records,
so every response keeps its shape, app 1.0 keeps working, and saved list items and Pick tonight
matches keep their identity. There are no posters: the app draws its own title cards. Nothing free
says where a title streams, so "Where to watch" goes away.

## Where TMDB and JustWatch are used

Read on `main` at `b67cad86`.

| Where | What | TMDB / JustWatch data |
| --- | --- | --- |
| `packages/backend/titles` | `TitleCatalog` (search, details, recommendations), the `Tmdb` port, `TmdbStub` for workers with no key, `TitleCache` | everything: titles, years, posters, backdrops, ratings, overviews, genres, runtimes, seasons, recommendations, JustWatch providers per country |
| `packages/backend/platform/src/tmdb-live.ts` | `TmdbLive` (bearer token), `tmdbFor(token, stage)` | the API calls |
| `packages/backend/platform/src/api-fetch.ts` | wires `TitleCatalog` with `tmdbFor` and the `TITLES` KV | — |
| KV `TITLES` (`alchemy.run.ts`, [alchemy.md](alchemy.md)) | raw TMDB answers under `tmdb:<path>?<query>`, up to 7 days, and `tmdb:pause` | cached TMDB content |
| Secret `TMDB_TOKEN` | `.env.pass.release`, `scripts/sync-prod-secrets.sh`, `.github/workflows/deploy.yml`, `worker-env.ts` | the key |
| Pair room SQLite (`room-schema.ts`, `pair-room-sqlite-store.ts`, `pair-room-pick-tonight-store.ts`) | list items' `media` (`kind`, `tmdb`, `year`, `posterPath`); Pick tonight swipes and matches (`kind`, `tmdb`, `name`, `posterPath`) | TMDB ids, TMDB poster paths, titles first chosen from TMDB results |
| Contracts | `contracts-domain/list.ts` (`TmdbId`, `TmdbImagePath`, `ListMedia`), `pick-tonight.ts`, `contracts-http-api/titles.ts`, `pick-tonight.ts`; golden fixtures; Swift `Wire/Titles.swift`, `Lists.swift`, `PickTonight.swift` | the shapes; field names carry "tmdb" |
| iOS `FeatureUs` | `TitleSource` (the client), `TmdbImage` (posters straight from `image.tmdb.org`), `PosterImage`, `AddTitleSheet`, `MovieCard` ("Where to watch", "JustWatch", ★ rating), `TitleCaption`, `WatchList` (streaming service filter by TMDB provider id), `PickTonightModel`, `PickTonightScreen` | shows all of it |
| iOS app | `SettingsView.swift` `DataCreditsView`: the TMDB section with its notice and the JustWatch section; `LandingDemo.swift` (made-up items with TMDB ids, no posters) | credits |
| Widgets | none: no widget shows titles or posters | — |
| Store listing | [app-store-listing.md](legal/app-store-listing.md): "Content rights" answer (TMDB titles and posters under its terms), the review notes line "Film and show titles and posters come from the TMDB API" | text |
| Store screenshots | shot 5 "Movie night" ([source README](images/app-store/source/README.md)): made-up titles with posters drawn for us, over the app's gradient tiles; no TMDB image | none, but it shows posters the app will no longer have |
| Privacy | [privacy.md](privacy.md), [privacy-policy.md](legal/privacy-policy.md), `apps/landing/src/pages/privacy.astro`: "our backend asks The Movie Database (TMDB) for titles like the ones on your list, by their TMDB numbers only" | text |
| Docs | [alchemy.md](alchemy.md), [release-checklist.md](release-checklist.md) (`TMDB_TOKEN`), [tier-lists.md](tier-lists.md) (no TMDB theme) | text |

## The sources

Terms read at their source on 2026-12-04. "Unverified" means it was not read at the source.

| Source | Licence and commercial use | Verdict |
| --- | --- | --- |
| **TMDB** API | [Terms](https://www.themoviedb.org/api-terms-of-use) (updated 2023-10-20): 2.A, no commercial use without a written agreement, and "charging users a fee for Your Application" is commercial; 1.C, nothing cached longer than 6 months, no derivatives; 1.D, on termination "promptly delete or otherwise purge all TMDB Content, including any cached content"; 3, the TMDB logo and the non-endorsement notice | out once Ourio sells anything |
| **JustWatch** (where to watch) | [Partner API](https://apis.justwatch.com/docs/) is by contract and partner token only, with branded links and attribution; the widget terms allow copies only for private, non-commercial use | out; no free commercial source exists |
| **Wikidata** | [Licensing](https://www.wikidata.org/wiki/Wikidata:Licensing): items and properties are CC0; text in other namespaces is CC BY-SA 4.0. Access rules: the [User-Agent policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy) (client name, version, contact; generic or empty agents get 403), [API etiquette](https://www.mediawiki.org/wiki/API:Etiquette) (requests in series, batch ids, cache), [rate limits](https://www.mediawiki.org/wiki/Wikimedia_APIs/Rate_limits) (new in 2026, "subject to change": 200 requests a minute for an unauthenticated client with a compliant User-Agent, 10 without; at most 3 at once; on 429 honour `Retry-After`, else wait 5 s). The Wikimedia Terms of Use were not read (unverified); nothing read restricts commercial reuse of CC0 data | **chosen** |
| Wikipedia text | CC BY-SA 4.0: commercial reuse with attribution, and changed text must be shared alike | not used; the Wikidata one-line description is CC0 and enough |
| Wikimedia Commons images | Commons takes only free media, no fair use; modern film posters are not free, so they are not there (how many posters Commons has: unverified) | not used: no third-party posters at all |
| **TVmaze** (shows) | [API](https://www.tvmaze.com/api): CC BY-SA, "can freely be used for any purpose" with credit and share-alike; at least 20 calls per 10 s per IP | possible later for shows (episodes, networks); share-alike on the data we derive needs a reading first. Not used now |
| OMDb | [Terms](https://www.omdbapi.com/legal.htm): "solely for personal, non-commercial purposes"; "You may not build a business utilizing the Contributions" | out |
| IMDb datasets | [Non-commercial datasets](https://data.imdb.com/non-commercial-datasets/): "personal and non-commercial use"; commercial access by contract | out |

### What Wikidata gives

| Need | From Wikidata | Notes |
| --- | --- | --- |
| Identity | P4947 (TMDB movie ID), P4983 (TMDB TV series ID) | the numbers TMDB gave, stated by Wikidata under CC0 |
| Title in the phone's language | item label in `pt-br`, then `pt`, then `en` (`languagefallback`), then P1476 (title) | well-known titles have labels in many languages; a smaller one often has only the English or original label (Arrival's `pt` label is "Arrival", not "A Chegada") |
| Year | P577 (publication date), the earliest; a show also P580 (start time) | |
| Genre | P136 labels in the language | labels read "science fiction film", not "Science fiction" |
| Runtime, seasons | P2047 (duration, minutes/hours/seconds), P2437 (number of seasons) | missing on many items |
| Overview | the item's description in the language | one line ("2016 film directed by Denis Villeneuve"), not a plot |
| Search | `list=search` (CirrusSearch) with `haswbstatement:P4947\|P4983`, so only items with a TMDB number | matches labels and aliases in every language; tried live: "прибытие" finds Arrival |
| Popularity order | search: Wikidata's top 20 text matches reordered by sitelink count (how many Wikipedias have an article); suggestions: CirrusSearch `srsort=incoming_links_desc` | rough stand-ins for popularity. Text relevance alone put Dune (2021) tenth for "dune" (tried live) |
| Suggestions ("titles like these") | the seed's first two genres, same kind, by incoming links | genre neighbours, not "people who liked this liked that" |
| TV shows | yes, the same way (P4983, P2437) | |
| Where to watch | no | |
| Posters, backdrops, logos | no (and not wanted) | |
| Ratings | no | |

### What the couple loses

Said plainly, for the owner and for the release notes:

- **No posters.** The list, the search results, the card and Pick tonight show our own drawn title
  cards: the title, the year and the genre on a colour from the design system, picked from the title
  so it is the same every time.
- **No "Where to watch".** No streaming services, no rent or buy, no JustWatch link, and no filter by
  service on the list.
- **No rating** (★ 7.6) and **no plot**: one line of description instead.
- **Weaker suggestions in Pick tonight**: popular titles of the same genres, not TMDB's
  recommendations.
- **Titles in English more often** in other languages, for less-known titles.
- **New and niche titles may be missing** until Wikidata has the item with its TMDB number. They can
  still be added as plain text, as today when TMDB finds nothing.

## Design

### One interface, two sources

`packages/backend/titles` gets a `TitleSource` interface: `search`, `details`, `recommendations`,
with today's responses. Two implementations:

- `TitleCatalog`, today's TMDB one, unchanged.
- `WikidataCatalog`, over a `Wikidata` port that sends one GET to `www.wikidata.org/w/api.php`.
  Its live layer is `platform/src/wikidata-live.ts`.

The routes pick one per caller through `TitleSourceChoice`. Its live layer
(`platform/src/title-source-choice-live.ts`) follows the quiz's access rule:

- On the dev stage it always picks Wikidata.
- For a pair, it picks Wikidata when `titles-free` is `on` for that pair.
- A caller with no pair gets Wikidata only once the flag is on for everyone.
- If the flags can't be read, the caller gets TMDB.

Both partners have the same variant, so the pair sees one source.

### Flag

`titles-free`, kind `flag`, `off` by default, `draft`. The dev stage ignores it, so Labs and
TestFlight builds pointed at dev get Wikidata with no admin step. On stage and prod it is off until
the owner turns it on in the admin. The app doesn't read it, so it isn't in `RemoteFlags.swift`.

### Shapes stay

App 1.0 decodes every response strictly, so nothing it receives changes shape:

- `tmdb` stays the TMDB number, read from Wikidata.
- `posterPath`, `backdropPath` and `rating` are optional keys, and are left out.
- `overview` is the description, or `""`.
- `watch` is `{ country, stream: [], rentOrBuy: [] }`, with no `link`.
- Search may return fewer runtimes than TMDB did (optional keys).

A partner on 1.0 and a partner on a newer build share one list. Because the id is the same, either
one can add an item and the other can open it, whichever source each is on.

The cost: app 1.0 shows the gradient tile with the title and an empty "Where to watch" with
"JustWatch" above "Not streaming in your region yet." That line is wrong under Wikidata, and the
credit names a source that sent nothing. A newer build hides the section when the server sends no
providers and no link. Whether 1.0 must be retired first is the owner's call
([checklist](#switch-over-checklist)).

### Being polite to Wikimedia

- **User-Agent:** `OurioTitles/1.0 (https://ourio.mikitahimpel.com/; title lookups) bot`. It has
  the product, a version, a contact page and "bot", as the policy asks. It contains no account,
  pair or person. The contact is the landing's public address, the same one the store listing gives.
  Switch it to `ourio.app` when that domain moves to the owner.
- **Cache (KV `TITLES`, keys under `wd:`):**
  - TMDB number to Wikidata item: 30 days, since ids don't change.
  - Each item, after we read it (title, year, kind, length, genre ids, description, sitelink
    count), or the fact that it has no TMDB number: 7 days.
  - Genre labels: 30 days.
  - Searches: 1 day.
  - Suggestion lists: 7 days.

  We cache what we read from an item, not the raw item, which runs to about 60 kB.
- **Requests:** ids are batched (up to 50 per `wbgetentities`). At most 3 requests run at once, so
  one search makes at most 3 upstream calls and a cold Pick tonight deck about 15.
- **429 and `Retry-After`:** nothing is asked until `wd:pause` expires (5 s when no header is sent).
  Cached answers are still served, as with `tmdb:pause`.
- **`maxlag`:** not sent. Every lookup has a person waiting, and the maxlag manual lets interactive
  tasks omit it.
- **Room to spare:** 200 requests a minute is far above what two people typing need. Workers share
  addresses, so the limit may be counted per User-Agent; a 429 only pauses us (unverified how
  Wikimedia keys it for Cloudflare egress).

### Saved items and the purge

Today the pair room keeps `ListMedia` (`kind`, `tmdb`, `year`, `posterPath`) and Pick tonight keeps
`kind`, `tmdb`, `name` and `posterPath`. After the switch, each part is handled like this:

| Kept field | After TMDB content is purged | Why |
| --- | --- | --- |
| `kind`, `tmdb` | kept | Wikidata states the same number under CC0, and every lookup goes through Wikidata. Whether TMDB counts a bare id as "TMDB Content" is unverified. If it does, the ids we keep are exactly those that Wikidata states. An item whose id Wikidata doesn't know gets a 404 from details, and the card shows the item's own text |
| `year` | kept | a fact, and Wikidata states it too |
| item `text`, match `name` | kept | the partner chose or typed it. A title is a fact, not TMDB's work |
| `posterPath` (items, swipes, matches) | **cleared** | a path into TMDB's image server, so TMDB content. A room migration that sets it to `NULL`, run once per room when it opens. The app already draws a card for a missing poster |
| KV `tmdb:*` | **deleted** | TMDB's raw answers |

So a saved item keeps working with no change: the app asks `GET /v1/titles/:kind/:tmdb`, and the
Wikidata source finds the item by its TMDB number.

Swipes last 24 hours, so their `posterPath` is gone a day after the switch anyway. Matches and list
items need the migration.

## Build plan

1. This doc (docs PR).
2. Backend: the `TitleSource` interface, `WikidataCatalog` and its tests, `wikidata-live.ts`, the
   `titles-free` flag and `TitleSourceChoice`. No response shape changes, and no app change is
   needed for dev to serve Wikidata.
3. App (one PR, behind nothing: it only reacts to what the server sends):
   - the drawn title card replaces `PosterImage`'s gradient, with title, year, genre and a design
     system colour;
   - "Where to watch" is hidden when there are no providers and no link;
   - the service filter is hidden when no item has providers;
   - the ★ is left out when there is no rating (it already is);
   - Settings credits Wikidata ("Film and show data from Wikidata, CC0") next to TMDB while both
     can serve.
4. At the switch-over: the room migration that clears `posterPath`, removing `TmdbLive`, the `Tmdb`
   port and `TmdbImage`, and the checklist below.

## Switch-over checklist

Before the first sale, in this order:

- [ ] **Decide on app 1.0** (owner). Either set a minimum version that retires it, or accept that it
      shows an empty "Where to watch" credited to JustWatch until it is updated.
- [ ] **Flag:** turn `titles-free` on for everyone on prod (admin, running, default `on`). Watch
      `titles unavailable` errors and 429s for a day.
- [ ] **Remove the TMDB token:** delete `TMDB_TOKEN` from the prod Worker, from the
      `Ourio Release` vault reference in `.env.pass.release`, from `sync-prod-secrets.sh`, from
      `deploy.yml` and from the GitHub secret. Then revoke the key in the TMDB account (owner, admin
      session).
- [ ] **Remove the code:** `TmdbLive`, `tmdbFor`, the `Tmdb` port, `TmdbStub`, `TitleCatalog`'s TMDB
      implementation, `TitleSourceChoice` (Wikidata only), and `TmdbImage` in the app. The
      contract names `tmdb`, `posterPath` and `TmdbImagePath` stay, because app 1.0 decodes them.
- [ ] **Purge the cache:** delete every `tmdb:` key in KV `TITLES` on every stage (list by prefix,
      delete). Check that none is left.
- [ ] **Purge the rooms:** ship the room migration that clears `posterPath`. Every room runs it when
      it next opens. Rooms that never open keep the paths until then (unverified whether TMDB would
      accept that; if not, open every room once with a maintenance job).
- [ ] **Store listing:** change the "Content rights" answer to
      > Yes, it contains third-party content, and we have the rights. Film and show titles, years
      > and genres come from Wikidata, released under CC0. The app shows no posters or other
      > third-party images.

      Change the review-notes line to "Film and show data comes from Wikidata (CC0); there are no
      posters." Retake shot 5 with the drawn title cards, since posters drawn for us suggest a
      feature the app no longer has.
- [ ] **About credits:** remove the TMDB section and its notice, and the JustWatch section. Keep
      "Film and show data from Wikidata (CC0)" with a link to wikidata.org. CC0 asks for no credit;
      we give it anyway.
- [ ] **Privacy:** in [privacy.md](privacy.md), [privacy-policy.md](legal/privacy-policy.md) and
      the landing's `privacy.astro`, replace "our backend asks The Movie Database (TMDB) … by their
      TMDB numbers only" with "our backend asks Wikidata … by title numbers only, never with your
      account or your partner's". Update the policy's date.
- [ ] **Docs:** [alchemy.md](alchemy.md) (the `TITLES` KV and `TMDB_TOKEN` rows),
      [release-checklist.md](release-checklist.md), this page's status.
