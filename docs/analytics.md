# Product analytics

What the app reports about how it is used, and why. The list is closed: the app can send only the
names in `ClientEventName` (`packages/contracts/domain/src/metrics.ts`), each with at most a short
detail from a closed list or a catalogue id, and a price on a purchase. There is no free text, no
note content or drawing, no name, no device identifier beyond the session the request already
signs with, and no third-party SDK. Adding a name or a detail is a privacy decision: add it here,
to `clientEventRules`, and to `docs/privacy.md`.

## The events

The server stamps the time and adds the pair. The four events before this list, and the three the
server records itself, are in [experiments.md](experiments.md#metrics).

| Event | Detail | Value | The question it answers |
| --- | --- | --- | --- |
| `SessionEnded` | `under-1m`, `from-1m` (one to three minutes), `from-3m` (three to ten) or `from-10m` | | How long do people stay? Reported when the app leaves the front, with the range the stay fell in and never the seconds. A stay the system ends while the app is in front is not counted. |
| `CatPetted` | none | | Do people touch the cat, and how often? |
| `CatFed` | `treat` (the day's shared treat) or `food` | | Is the daily treat a habit? Do people feed beyond it? |
| `CatPlayed` | the toy's id, when there is one | | Which games are played? |
| `CatCalled` | none | | Do people call the cat over? |
| `TrickDone` | the trick's id | | Do the learned tricks get used? Reported when the cat does a trick it was asked for at the school. |
| `TrickTaught` | the trick's id (`high-five`) | | Which tricks are taught, and how far? Reported for each star the room takes, in the `cat-school` flag. |
| `RoutineSent` | none | | Do pairs send each other routines? |
| `CatChosen` | the cat's id from the picker | | Which cats do people choose? |
| `TemperamentShown` | the temperament's id | | Do people see their cat's temperament, and which ones come up? |
| `NoteOpened` | `widget` or `app` | | Are notes read from the widget or inside the app? (Drawing and sending a note are counted by the server as `NoteSent`.) |
| `DecoratingOpened` | none | | Do people decorate the room? |
| `RoomItemPlaced`, `RoomItemMoved`, `RoomItemPutAway` | the item's id | | Which pieces go into rooms, and which come back out? |
| `RoomCustomised` | what was changed, when that exists | | Do people change the room itself? |
| `RoomOpened` | `room` or `city` | | Which of Ourio's rooms do people spend time in? With the `rooms` experiment: does one room hold a pair as well as two? It also makes a person active that day in the admin, since app 1.0 sends no `AppOpened`. |
| `ShopOpened` | none | | Is the shop found? |
| `ShopItemViewed` | the item's id | | Which items draw a look? |
| `ShopItemBought` | the item's id | price in coins | What do people spend their coins on? |
| `ShopOfferViewed` | the bundle's id, or the deal's item | | Which offers are seen: the week's bundle, the day's deals, the other bundles? |
| `ShopBundleBought` | the bundle's id | price in coins | Which bundles sell? |
| `ShopPurchaseUndone` | the item's or bundle's id | coins given back | What do people take back within the five seconds? |
| `ShopDailyGiftClaimed` | `coins` or the treat's id | coins given | Does the free gift bring people back each day? |
| `ShopGiftSent` | the item's id | price in coins | What do people buy for each other? (Never the note.) |
| `StreakOpened` | none | | Is the streak looked at? The streak is the card at the top of Us, so it is sent each time Us shows it. |
| `StreakMilestoneSeen` | the badge's day: `day-3`, `day-7`, `day-14`, `day-30`, `day-50`, `day-100`, `day-200` or `day-365` | | How far do streaks get? Sent with `StreakOpened` on a day that is lit and is a badge's ("Day 7 is in."). |
| `WidgetAdded` | the family: `system-small`, `system-medium`, `system-large`, `accessory-circular`, `accessory-rectangular` or `accessory-inline` | | Which widget sizes go on the Home and Lock Screen? Each time the app comes to the front it compares WidgetKit's families with the ones it saw last; the first look counts every family already there. |
| `WidgetRemoved` | the family | | Do widgets stay? Reported when the last widget of a family goes. |
| `WidgetKindAdded` | the kind, from a closed list: `cat`, `us`, `partner`, `coins`, `memory`, `day`, `block`, `lock-us`, `lock-streak`, `lock-cat`, `lock-partner`, `note`, `drawing`, or `other` for a kind the list doesn't name yet | | Which widgets go on the Home and Lock Screen? The same look as `WidgetAdded`, by kind instead of size; the first look counts every kind already there ([widgets.md](widgets.md#measuring-it)). |
| `WidgetKindRemoved` | the kind | | Which widgets are taken off? Reported when the last widget of a kind goes. |
| `WidgetButtonTapped` | `pet` or `treat` | | Are the widget's buttons used? |
| `PickTonightOpened` | none | | How many Pick tonight sessions a week? |
| `PickTonightPlanned` | none | | How many matches become tonight's date? |
| `MouseHidden` | none | | How many mice are hidden a week? (Never the spot or the line.) In the `mischief` flag. |
| `MouseFound` | none | | How many hidden mice are found? |
| `ProfileOpened` | none | | Is the profile ("Us") visited? |
| `SignInPromptShown` | none | | How often is Sign in with Apple offered? |
| `SignInPromptAnswered` | `accepted` or `dismissed` | | And taken up? |
| `OnboardingStepViewed` | the step's id | | How far into onboarding do people get? |
| `OnboardingStepAnswered` | the step's id | | Which steps are answered? (Never the answer: that is in `onboarding_answers`.) |
| `OnboardingStepSkipped` | the step's id | | Which steps are skipped? |
| `AgeGateStopped` | none | | How many are turned away for being under 13? |
| `TipShown` | the tip's id | | Which hints after the onboarding are seen? A pair in the `hints` holdout reports the hint it would have had as `<id>-hold`. The widget offers report here too, as `widget-partner` and `widget-goal` ([widgets.md](widgets.md#the-offers)). `invite-cat` is the cat asking an account with no partner to invite them ([onboarding.md](onboarding.md#without-a-partner)), with `TipAction` for its Invite and `TipDismissed` for Not now; it is in no holdout. |
| `TipDismissed` | the tip's id | | Which hints are closed without trying them? |
| `TipAction` | the tip's id | | Which hints lead to the thing they point at? Only within 24 hours of the show. For a widget offer, "Show me how" was tapped. |
| `ClueFound` | the beat's id (`empty-basket`) | | How far do pairs get in a story episode? Reported once per clue found, in the `story` experiment. |
| `CaseSolved` | the episode's id (`fish-plush`) | | How many pairs reach the end of an episode? |
| `InviteShared` | `messages`, `copy` or `other` | | Which way do invite links go out? From the share sheet's answer. |
| `InviteLinkOpened` | `app` (the link opened the installed app), `after-install` (the first launch found it on the clipboard) or `web` (its page was served) | | Where are invites lost? `web` is counted by the server when a browser loads `/i/<code>`, apart from anyone (`event_details` only, never the code); link previews from Messages and chat apps are left out. |
| `PushReceived` | the notification's kind: its thread (`notes`, `reactions`, `streak`, `draw-guess`, `cat-nudge`…) | | Do notifications arrive? The notification extension notes each alert that sets `mutable-content`; the app counts them when it next comes to the front. Which threads that is: [cat-nudge.md](cat-nudge.md#pushes-today). |
| `PushOpened` | the same | | Which notifications bring people in? `invite` is the local reminder to invite the partner, which only `PushOpened` counts: no extension sees a local notification arrive. |
| `PaywallShown` | where the Plus sheet came up: `home`, `settings`, `shop`, `report` (the couple quiz) or `games` (a feature module's sheet, such as tier lists) | | Is Plus seen, and from where? |
| `PaywallSkipped` | the same place | | How often is the offer closed with no purchase started? Sent when the sheet closes while it offers Plus and Buy was not tapped. |
| `PurchaseStarted`, `PurchaseCompleted` | the plan: `monthly` or `yearly` | | How many who start buying Plus finish? Completed once the App Store took it, even before the server bound it. |
| `PurchaseFailed` | `cancelled`, `pending` (Ask to Buy, a bank check), `unverified` or `failed` | | Why don't they? Never the error's text. |
| `WhatYouGetShown` | | | Is the onboarding page of what is free and what is Plus seen? Not sent yet: the page comes with the onboarding quiz. |
| `QuizStarted`, `QuizFinished` | the quiz pack's slug | | How many start the couple quiz, and finish it? Finished once the server kept the answers. |
| `TiersOpened` | none | | Is the tier lists card found? Once each time its sheet opens. |
| `TiersGameStarted` | the theme's slug | | Which themes start games? |
| `TiersRanked` | the theme's slug | | How many finish their list? Sent once the server kept it. |
| `TiersGuessed` | none | | Do people guess the partner's list, or skip? |
| `TiersSideBySideOpened` | none | | How many games are seen side by side? Never a card's row or a guess. |
| `TiersTogetherMade` | none | | Is "make one together" used? Sent on a shared list's first save. (Plus) |
| `TiersThemeMade` | `template` or `library` | | How do people make their own themes? Never its name or cards. (Plus) |
| `ReportOpened` | `side-by-side` or `reading` | | Do pairs look at their results, and with Plus at the reading? Once each time the results come on screen. |
| `RecapShown` | none | | Do pairs get a weekly recap? Once per week per phone, the first time the Us tab's card draws that week ([weekly-recap.md](weekly-recap.md)). Never a count from the card. |
| `RecapOpened` | none | | Is the recap opened? Each time its sheet comes up. The Plus sheet opened from it is `PaywallShown` with `recap`. |
| `NoteReacted` (server) | the reaction (`heart`) | | Does the partner answer a note? Counted when a reaction is set, not repeated or taken back. Notes have no replies. |
| `PickTonightMatched` (server) | none | | How many matches per session? Counted when the room makes a match, for the partner whose ♥ made it, whether or not either has the screen open. Builds before 1.2 also report it from the app; the server drops their copy. |
| `GameStarted` (server) | the game: `draw-guess`, `who-knows`, `sudoku`, `shelf`, `keys`, `checkers` or `kitchen` | | Which games do pairs start? A drawing sent in Draw and guess, a round's first answer in Who knows who, a round begun in a game for two. |
| `GameFinished` (server) | the game: a care game (`feed`, `water`, `laser`, `brush`), `cook`, `draw-guess` or `who-knows` | | Which games are played to the end? A care game or a cooked dish when the room journals it, a riddle solved or given up, a Who knows who round revealed. The games for two end on the phones, which the server can't see, so they have only `GameStarted`. Never a score. |
| `PairDissolved` (server) | `unpaired`, `blocked` or `account-deleted` | | How do pairs end? For the one who ended it, or for the partner when they deleted their account. |
| `PartnerLeft` (server) | the same | | The same moment, for the partner left behind: what do they do next? |
| `AccountDeleted` (server) | none | | How many leave? Declared, not recorded: the account's analytics id goes with it, so the event would have no person. |

An id is a name the app ships (letters, digits and hyphens, at most 40), never something a person
typed. The server skips, and does not count, an event with a detail on a name that takes none, a
missing detail where one is needed, a word outside a closed list, a value anywhere but a price, an
unknown name or a malformed event id; the rest of its batch is counted and the answer is 204, so a
phone never loses good events for one bad one. Only a body that is not a list of at most 20 events
is refused with 400. The number skipped is logged, never the event.

Each event carries an `id`, a random UUID the phone gives it when it is queued (builds before
1.0.1 send none; the server makes one for those and for what it records itself). A batch sent again
after its answer was lost carries the same ids, and every query over Basin counts each id once, so
nothing counts twice. The server keeps no ids of its own for this. What the server records about a
round or a match (`PickTonightMatched`, `GameStarted`, `GameFinished`) takes its id from a hash of
what it is about (the pair, the game and the round), so a retry, or the partner's own call on the
same round, gives the same id and counts once.

`analytics features` shows each of these areas: Streak, Pick tonight, Games, Hide and seek (the
mouse) and Story, with the share of active pairs that did it. A share needs at least five pairs on
both sides (`minimumGroup`), so an event that some pairs have can still show no number.

## The first launch (`AppFirstLaunched`)

Before anything else, an install has no account, so its first launch is not an event above.
A launch before onboarding is done, on a phone where no earlier build ran, reports it once to `POST /v1/installs` (`InstallReport` in
`packages/contracts/http-api/src/installs.ts`), with no session:

- a random install id, made on the phone for this report and never sent with anything else. The
  server keeps the first report per id, so a retry counts once. It is not the device id and is
  never joined to an account;
- how the first launch began: `invite-link`, another `link` to the app, or `direct`;
- the `ct` or `utm_campaign` of that link, when it had one. The App Store's own campaign token and
  referrer never reach the app (Apple shows them only in App Store Connect), and the app asks for
  no advertising identifier, no tracking permission and nothing to fingerprint the phone;
- the App Store storefront's country (`FRA`), and the build and system the request carries.

The app waits three seconds so a link that opened it can be read, and tries again on the next launch when the
report could not leave. They are kept in `app_installs` (D1) and nowhere else. Since no install is linked to an account,
"installed → signed in → paired" on the Overview compares counts, not people: installs since the
first report against all accounts and pairs. The analytics switch drops these reports too.

## Declared, not sent

These names are in the contract and counted when they come, but the app has no moment for them
today, so no build sends them. Each is sent once the thing it names is in the app:

| Name | Why nothing sends it |
| --- | --- |
| `CatCalled` | A double tap on the floor is routed as a call (`CatTouchRouter`), but the room does not act on it. |
| `SignInPromptShown`, `SignInPromptAnswered` | The prompt (`SaveAccountCard`) is not in the app; Sign in with Apple is a row in Settings. |
| `OpeningWatched`, `OpeningSkipped` | There is no opening cinematic, only the launch splash. |
| `WhatYouGetShown` | The onboarding has no page of what is free and what is Plus. |
| `RoomCustomised` | Walls, floor and window can't be changed. |
| `NoteOpened` with `widget` | No widget opens a note (`app` is sent). |

`CatChosen` is sent when the onboarding's coat is continued with (a skip chooses nothing), and
`TemperamentShown` once each time the cat's sheet shows her temperament.

## Crashes

Sentry is the only crash reporter, for the app and the Worker (Worker side:
[observability.md](observability.md#crash-reports)). Crashes never go through the events above:
there is no `AppCrashed` event, and nothing about a crash reaches our own backend.

The app starts sentry-cocoa (`apps/ios/Nooki/Crashes/CrashReports.swift`, first thing in
`OurioApp.init`) when its build has a DSN: `BILLET_SENTRY_DSN` at build time, Info.plist
`SentryDSN`. A build without one never starts the SDK. Debug builds report only when also built
with `BILLET_SENTRY_IN_DEBUG=YES`; TestFlight and App Store builds get the DSN from the TestFlight
workflow ([testflight-ci.md](testflight-ci.md)). The Sentry environment is `debug`, `testflight`
or `appstore`.

What it sends:

- crashes from the SDK's crash handler, app hangs, and watchdog terminations;
- MetricKit's diagnostics with their call stacks: crashes, hangs, CPU and disk write exceptions
  and slow launches (`enableMetricKit`, `experimental.metrickit.enabledDiagnosticReports`). A
  crash can arrive twice, once from each; MetricKit also sees terminations the handler cannot.

Each report holds the stack, the device model, iOS and app version and build, and the IP address
Sentry receives it from, from which Sentry derives a coarse location (country, region, city). It
never holds an account, pair or device id of ours, Sentry's install id, a name, a note or any text
typed in the app. `sendDefaultPii` is on only so the SDK lets Sentry take that address; in
sentry-cocoa 9 it changes nothing else that is enabled. There are no breadcrumbs, screenshots, view
hierarchy, session replay, sessions, logs, metrics, failed-request reports or tracing, and the SDK
adds no trace headers to the app's requests. `beforeSend` drops any request, breadcrumbs and
extras and replaces the user with `ip_address: {{auto}}` alone, which Sentry fills in.
The Sentry projects' setting "Prevent Storing of IP Addresses" must be off, or the address and the
location are dropped.

`Perf/PerfMetrics.swift` is separate: Labs' daily MetricKit performance numbers, kept on the phone.

Symbols: the TestFlight workflow uploads the archive's dSYMs to the Sentry project `ios` with
`SENTRY_AUTH_TOKEN`; without the token it uploads nothing and says so in the run.

## Basin

Basin (Cloudflare Pipelines, Catalog and SQL) is the one store of product events. D1 keeps product
data only. Analytics Engine has no person and samples rows, so it cannot answer funnels or
retention; Basin keeps every event.

The Worker sends each accepted event to the stream `EventStream` (binding `EVENT_STREAM`); the
pipeline `EventPipeline` writes it to the Iceberg table `analytics.events` in the bucket
`Analytics`, through the sink `EventTable`. The site's visits go to their own table,
`analytics.web_events` ([web-analytics.md](web-analytics.md)). One row per event:

| Column | What |
| --- | --- |
| `id` | the app's event id, a server-made UUID, or for a row copied from the old D1 counters an id made from its D1 key |
| `ts` | epoch milliseconds: when the server took the event (a copied row: its first time that day) |
| `day` | the UTC day, `YYYY-MM-DD` |
| `name`, `detail`, `value` | the event as above; `value` is a price in coins (a copied detail row: the day's sum) |
| `analytics_id` | the person, as a random id, never the user id; null when there is no person |
| `pair_ref` | the pair hash (`pairHashOf`), null before pairing |
| `app_version`, `os` | what the app reported with it; null for what the server records |
| `source` | `app`, `server` or `legacy` (copied from D1) |
| `count` | 1, or a copied row's day count |

- **`analytics_id`** is made on a person's first event and kept in `users.analytics_id` (D1). The
  account's deletion takes the row, so that person's events stay in Basin with no way back to
  anyone: they still count, as nobody.
- **`pair_ref`** is the existing pair hash, the first 16 hex digits of SHA-256 over a fixed prefix
  and the pair id. It is one-way, and the admin computes it from the pair ids it knows to join
  variants and the pair page, so no new column on the pair is needed.
- **Duplicates** are removed in the queries: each `id` counts once.
- **Latency**: the sink closes a file every 60 seconds (`eventRollSeconds` in `alchemy.run.ts`);
  an event shows in Basin SQL after that.
- **What stays in D1**: `app_installs` (first launches, before any account) and the coin economy
  (`economy_days`, `economy_pair_days`; see [economy.md](economy.md#metrics)).

The admin panel ("In the app", Overview, Retention, Journeys, Trends) reads Basin SQL with the
Worker's read token ([admin.md](admin.md)); without the token those pages answer 503. For each
event it shows the daily counts over the chosen range (7, 30 or 90 days), how many pairs did it at
least once in the last 7 days, and how many people did it. Under "Most chosen" it shows the five
most chosen things per name over the same range, with the coins spent for purchases.

The days before Basin were copied once from D1's old counters (per person and day, and per detail
and day) as `source = legacy` rows, with ids made from their D1 keys. The queries take only legacy
rows up to the last copied day and the stream's own rows after it, so no day counts twice. The D1
tables and Analytics Engine's dataset are gone.

## Maintenance

The sink commits a file to `analytics.events` every minute, and each commit adds an Iceberg manifest.
Basin SQL refuses a query that would read more than 5,000 manifests (`40020 scan limit exceeded`),
so the catalog runs two jobs every hour, declared on `AnalyticsCatalog` in `alchemy.run.ts`:
compaction into 128 MB files, and snapshot expiration (older than 7 days, keeping at least 100).

- **The credential**: the jobs run with a token kept by the catalog, an account token with Workers
  R2 Data Catalog Write and Workers R2 Storage Write ("billet R2 catalog maintenance", made
  2026-12-28 for both stages). Cloudflare shows only whether it is there (`credential_status`).
  Without it the jobs stay enabled on paper and never run, which is how prod reached 9,009
  manifests by 2026-12-28. A new stage, or a revoked token, needs it set again:
  `wrangler r2 bucket catalog compaction enable <bucket> --token <token>`.
- **Checking**: `GET /accounts/<account>/r2-catalog/<bucket>` returns the maintenance config and
  the credential's status.

## On the phone

Events wait in a small file in the app group (`analytics-events.json`), at most 100: past that, the
oldest are dropped, so a phone that is offline for long loses its oldest events, never the app's
speed. They are sent 20 to a request a few seconds after one is recorded, when the app comes to the
front and when it goes to the background. Features record through one `EventReporter`
(`packages/ios/core/Sources/Transport/EventReporter.swift`) given to their stores in `init`; an event
that breaks its name's rule is dropped on the phone and never sent. Each event is given its random
`id` when it is queued (one saved by an older build gets one on launch), and keeps it through every
retry. A request the server refuses with 400 (a malformed body: the server skips a bad event on
its own) is dropped rather than retried; any other failure keeps the events for next time. Once a
batch is answered, exactly its events are removed, by id: events recorded while it was in flight
stay, even when the queue was trimmed to 100 meanwhile. Sign-out forgets them.

Only the real client reports: `/v1/events` needs a session, so demo builds, which have no account,
send nothing.

## Switching it off

The service status (`GET /v1/status`, and in the flags answer) carries `analytics.enabled`. It is
on unless set to `false` in the admin panel's Maintenance section. Off:

- the app stops recording and drops what it was holding, within a minute (it re-reads the status
  on every foreground and every 60 s);
- the server answers `POST /v1/events` with 204 and drops the events unread, before it reads the
  session or the database, so older builds stop counting too.

Switching it on again starts counting from that moment; nothing from the off period is recovered.

## Rate limits

`POST /v1/events` keeps its limit of 60 requests a minute per caller (the `events` group in
`packages/backend/platform/src/rate-limit.ts`), and one request carries at most 20 events, so the
app's batching stays far below it.
