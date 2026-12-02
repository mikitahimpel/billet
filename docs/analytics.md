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
| `StreakOpened` | none | | Is the streak's flame looked at? |
| `StreakMilestoneSeen` | the milestone's id | | How far do streaks get? |
| `WidgetAdded` | the widget kind, when known | | Which widgets are added? Once per kind. |
| `WidgetButtonTapped` | `pet` or `treat` | | Are the widget's buttons used? |
| `PickTonightOpened` | none | | How many Pick tonight sessions a week? |
| `PickTonightMatched` | none | | How many matches per session? |
| `PickTonightPlanned` | none | | How many matches become tonight's date? |
| `MouseHidden` | none | | How many mice are hidden a week? (Never the spot or the line.) |
| `MouseFound` | none | | How many hidden mice are found? |
| `ProfileOpened` | none | | Is the profile ("Us") visited? |
| `SignInPromptShown` | none | | How often is Sign in with Apple offered? |
| `SignInPromptAnswered` | `accepted` or `dismissed` | | And taken up? |
| `OnboardingStepViewed` | the step's id | | How far into onboarding do people get? |
| `OnboardingStepAnswered` | the step's id | | Which steps are answered? (Never the answer: that is in `onboarding_answers`.) |
| `OnboardingStepSkipped` | the step's id | | Which steps are skipped? |
| `AgeGateStopped` | none | | How many are turned away for being under 13? |
| `TipShown` | the tip's id | | Which hints after the onboarding are seen? A pair in the `hints` holdout reports the hint it would have had as `<id>-hold`. |
| `TipDismissed` | the tip's id | | Which hints are closed without trying them? |
| `TipAction` | the tip's id | | Which hints lead to the thing they point at? Only within 24 hours of the show. |
| `ClueFound` | the beat's id (`empty-basket`) | | How far do pairs get in a story episode? Reported once per clue found, in the `story` experiment. |
| `CaseSolved` | the episode's id (`fish-plush`) | | How many pairs reach the end of an episode? |
| `AccountDeleted` (server) | none | | How many leave? Written to Analytics Engine only: the account's own counts are deleted with it. |

The opening's cinematic is covered by `OpeningWatched` and `OpeningSkipped`.

An id is a name the app ships (letters, digits and hyphens, at most 40), never something a person
typed. The server refuses with 400 a detail on a name that takes none, a missing detail where one
is needed, a word outside a closed list, and a value anywhere but a price.

## Where it is kept

- **`pair_events`** (D1): per person, pair, name and UTC day, a count, with the build and system
  the app sent that day. The same table as before, so the funnel and the admin's per-pair views
  see the new names too, and the admin can split pairs by build past Analytics Engine's 90 days.
- **`event_details`** (D1): per name, detail and UTC day, a count and the sum of the values. No
  person and no pair, so it can say which cats and items are chosen without saying by whom.
- **`economy_days`** and **`economy_pair_days`** (D1): the coin economy, apart from the events above.
  Per UTC day and source, the coins that came in and went out; per pair and UTC day, the coins
  earned, the balance after the last change and which daily caps were reached. Written by the
  pair's room after each commit that enters coins, never in the request path and never failing it.
  No person, no note, no item: see [economy.md](economy.md#metrics).
- **Analytics Engine** (`EVENTS`): one row per event, with the detail as `blob6` and the value as
  `double2`. See [experiments.md](experiments.md#analytics-engine).

The admin panel's "In the app" page (`GET /admin/api/app-events`) reads the two D1 tables. For
each event it shows the daily counts over the chosen range (7, 30 or 90 days), how many pairs did
it at least once in the last 7 days, and how many people did it. Under "Most chosen" it shows the
five most chosen things per name over the same range, with the coins spent for purchases.

## On the phone

Events wait in a small file in the app group (`analytics-events.json`), at most 100: past that, the
oldest are dropped, so a phone that is offline for long loses its oldest events, never the app's
speed. They are sent 20 to a request a few seconds after one is recorded, when the app comes to the
front and when it goes to the background. Features record through one `EventReporter`
(`packages/ios/core/Sources/Transport/EventReporter.swift`) given to their stores in `init`; an event
that breaks its name's rule is dropped on the phone and never sent. A request the server
refuses with 400 is dropped rather than retried; any other failure keeps the events for next time.
Sign-out forgets them.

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
