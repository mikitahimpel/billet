# Ourio Plus for two

**Status:** approved by the owner 2026-12-04, with the recommended answer to every open question
([Decisions](#decisions)); being built in the order of the [build plan](#build-plan). It follows the
template the owner chose: do what established couple apps do. The daily core stays free; Plus adds
more of the things a pair already likes, one subscription for both. It extends
[subscription.md](subscription.md) (Plus v2, the parcel, what is built) and
[web-flows.md](web-flows.md) (the couple quiz, its scoring and report), and changes two rules of
subscription.md: a paywall may now stand at the end of onboarding, and 13 to 17 may be offered Plus
behind their own flag ([Age](#age-work)).

## What is free and what is Plus

| | Free | Plus | In code today |
| --- | --- | --- | --- |
| Notes, drawings, photos, widgets (every style that exists), streak, cat care, the shipped games (care games, Who knows who, Draw & guess), Pick tonight, daily Who knows who | yes | the same | built |
| **Games in the chest** ("Play together", [games-in-room.md](games-in-room.md#ourio-plus)): Sudoku for two, A way up, Hide & seek, Checkers, the mystery, and every new game (Two keys, Dots and boxes, Meet in the middle) | one whole game of each; the mystery's first case in full | every game, as often as you like; every case | `GET /v1/play`, the room's `play_free`, `play-place` flag |
| The couple quiz: both partners' answers side by side, "same on 6 of 10" | yes | the same | scoring and report in `packages/contracts/flows`; no app screen |
| **1. Question packs and the pair report.** The reading of the quiz (themes, where you differ, something to talk about and an idea to try for each), and a new quiz pack each month | the first pack's answers | the reading of every pack, every pack after the first | the reading's data (`PairReport`, `prompt`) exists; packs, `talk` lines and screens do not |
| **2. Cat looks.** Extra coats and a wardrobe; the monthly parcel and room for more | three coats | three more coats, wardrobe pieces, a parcel a month, 12 pieces placed and 9 photos | parcel and room space **built** (Plus v2); tuxedo, black and calico coats in `CatCoat` but hidden ("read badly" on dark cards); wardrobe not built |
| **3. Widget styles.** Extra looks for the widgets | every widget and look there is today | more styles | widgets built; no style setting |
| **4. Weekly recap.** One card a week for the pair: what you did together, with a few plain insights ([weekly-recap.md](weekly-recap.md)) | the week's counts | the few insights | designed; behind `weekly-recap` |
| Coins | earned; packs as small one-off buys | the same | packs built behind `payments` |

Nothing free today becomes Plus: the games in the chest were never released. Price: **$4.99 a month, $39.99 a year, 7 days free on the yearly
plan** for Apple Accounts that never had a trial in the group; one subscription covers both
partners (`plusProducts`, already at these prices).

### The cheapest first release

| Release | Plus holds | New work | Why this order |
| --- | --- | --- | --- |
| **1 (stage 1)** | the reading of the couple quiz + the parcel + room space | the quiz and report screens in the app, `talk` lines, server routes, the new paywall copy | the parcel and space are built; the quiz's scoring is built; the report is the one Plus item a person understands at the paywall |
| **1b (stage 2)** | the same | the quiz and paywall at the end of onboarding, the age work | needs the experiment and the age work, not new content |
| 2 | + weekly recap | one card, computed on read from the room ([weekly-recap.md](weekly-recap.md)) | data exists; no art |
| 3 | + widget styles | a style setting shared through the App Group, 3–4 looks | art per style and size |
| 4 | + cat looks | fix the three hidden coats; wardrobe needs models and attachment points on the cat | the most art and animation work |
| 5 | + a pack a month | writing 10 questions with lines, monthly | an ongoing cost, not a build cost; start only when there are subscribers to keep |

Release 1 promises no monthly pack: the paywall lists only what exists on the day it ships, as
Apple's rule on dormant features asks (2.3.1, 2.5.19).

## What others do

US App Store, read 2026-12-04 (each app's page, by a research pass; prices are the page's
In-App Purchase list, which does not say which plan is current).

| App | Free core | Paid | One sub for both | Prices listed | Age |
| --- | --- | --- | --- | --- | --- |
| **Twogether** (id6768528982), closest to us | "the pet, the daily question, every game, notes, letters, memories, the calendar, shopping lists…" | more AI coach chats, date planning, "the full catalog of weekly quests, weekly insights, and extra pet species and wardrobe items" | yes, "One subscription covers both of you" | $8.99 a month, $69.99 a year, 7-day trial on the annual | 4+ |
| **Paired** (id1469609343) | daily questions, pairing, dates | "guided journeys, expert-led topics, games and quizzes" | not stated | $14.99 a month; yearly $29.99–$74.99 (several) | 18+ |
| **Widgetable** (id1641107226), friends not couples | widgets, pets | "unlimited access to all features"; diamonds, pet eggs, pet food | not stated | $1.99–$4.99 a month, $19.99 a year, trial; packs $0.99–$4.99 | 13+, ads, loot boxes |
| **Love8** (id6448163027) | not itemised | not itemised | plans named "For 2 Users" | weekly $2.99–$4.99, $9.99 a month, $29.99–$39.99 a year; coin pack $1.99 | 16+ |
| **Between** (id458035189) | chat, calls, emoticons | Plus: "No Ads, More Special Features" "for you & your partner" | yes | $2.99 a month, $24.99 a year, $26.99 lifetime; hearts $0.99–$8.99 | 4+ |

What we take from them: a free daily core (all five); content packs and a report as the paid core
(Paired, Twogether); pet looks and weekly insights (Twogether); one subscription for two
(Twogether, Between, Love8); coin packs as small one-off buys (Widgetable, Between). What we don't:
weekly plans, ads, loot boxes, AI chat, several prices for one plan. Ourio is cheaper than Paired
and Twogether.

## Free limits like competitors

The owner is considering limits on features that are free today, as Paired and Twogether have. This
section details the proposal; nothing in it is decided.

**Who they reach.** Only pairs formed after the limits go live. Every pair formed before keeps
everything it has, for as long as it lasts. One flag, `free-limits` (kind flag, default `off`),
with `pairedSince` set to the launch minute: the flags service already leaves out older pairs and
remembers a pair's variant ([experiments.md](experiments.md#what-an-experiment-is)). An unpaired
account gets no flags, so no limits.

**Never limited:** notes, photos and drawings with the partner, without a count; the partner's
answers anywhere; anything already made or kept (history, photos on the wall, placed pieces,
bought or chosen items); export or saving to the phone; one daily Who knows who round; caring for
the cat; the streak. A limit only stops adding the next thing past it.

| Limit for new free pairs | Enforced today by | Where to enforce | Apps 1.0 | App Review (3.1.2) | Risk |
| --- | --- | --- | --- | --- | --- |
| **Widget kinds:** a basic set free (note, latest drawing, cat, lock-screen us/streak), the rest Plus (memory photo, day, partner, coins, the configurable block, more lock widgets) | nothing: 17 kinds in `apps/ios/OurioWidgets`, all free | client only: WidgetKit can't hide a kind per account, so a Plus widget draws a calm "Part of Ourio Plus" face with a button into the app | unaffected: 1.0 has no flag reader for it and shows all; a 1.0 phone in a new pair stays unlimited | allowed: features may sit behind a subscription; the face must not look broken or nag | a widget already on the Home Screen of a new free pair would turn into the Plus face when the flag starts; acceptable only because older pairs are left out. Widgets are an install driver: limiting them may cut word of mouth |
| **Games past a daily allowance**, or some games Plus | no play limit; only coins are capped (`games` cap, 4 a day, server, `economy.ts`) | server for anything that earns or is shared (the room's `decide`); the care games are client-side, so their allowance would be client-only | 1.0 never sees a refusal if the server keeps answering 1.0 callers as today (refuse only callers at or above the limits build) | allowed; but care games are how the cat is cared for, and care is free: limit only games that are not care (the cat is scenery, not a mechanic) | high: it is the core loop competitors keep free (Twogether: "every game"). Recommendation: no game limit |
| **Question packs** | new; nothing to enforce | server: `GET /v1/quiz` returns only the free pack's questions and the reading only with Plus | none: new routes | allowed (Paired sells topics) | low |
| **Wall photo slots / placed pieces** | client only: `MomentWall.freeSlots` 6 / `plusSlots` 9, `DecorLayout.maxPlaced` 8 / `plusMaxPlaced` 12; the room does not check | client, as today; a server check in the room's `decide` would also refuse 1.0 phones, so it waits until 1.0 is gone | 1.0 keeps today's limits, which already exist | already shipped as Plus v2 perks; lowering the free numbers for new pairs is allowed, never for existing ones | low; lowering below 6 / 8 makes a new room look empty |
| **Pick tonight plans** | no limit; matches and plans are counted (`PickTonightPlanned`) | server: the room's Pick tonight decides; refuse a plan past N a week for callers at or above the limits build | unaffected (old builds unlimited, as above) | allowed | medium: a refused plan after a match feels like a broken promise; prefer a weekly count shown before swiping |

**Apps 1.0.** No response shape changes. Server checks apply only to callers whose app version is at
or above the limits build, so a 1.0 phone in a new pair never meets an error it can't decode; it
simply stays unlimited until it updates.

**App Review.** 3.1.2(a) forbids taking away primary functionality existing users already paid
for: no existing pair loses anything, and nobody ever paid for these features. 2.3.1 and 2.5.19:
the limits and their flag are in the reviewed build and the review notes. The limit screens show
what is free next to what Plus adds, with Skip, like the paywall.

**Recommendation.** Start with question packs only (new content, no loss to anyone), keep the
wall and room limits as built, and measure release 1 before limiting widgets or Pick tonight.
Don't limit games.

## The flow

```text
Onboarding (stage 2, experiment arm "paywall"):
 welcome → the server's questions → couple quiz (10, each skippable) → together since → cat
   → invite → notifications → widget → What you get → Plus (Skip) → Home
Later, in the app (stage 1 and 2):
 Us tab → Couple quiz card → quiz → side by side (free) → reading (Plus) ─tap─► Plus sheet
 Moments of wish: a locked pack, a hidden coat, a widget style, the recap's insights → Plus sheet
```

- **Stage 1** ships the quiz and report in the Us tab and the Plus sheet's new copy, with no
  onboarding change.
- **Stage 2** adds the quiz and the two last pages to onboarding. Experiments are per pair, and an
  inviter usually finishes onboarding before the partner joins, so **the onboarding paywall shows
  only on a phone that is paired when it reaches the end**: always the joiner, and an inviter whose
  partner joined while they were still in onboarding. An unpaired inviter goes straight to Home
  and meets Plus later, at the report. The analysis is per pair (intention to treat): a pair in the
  `paywall` arm counts whether or not either phone saw it.
- **Skip** is a full-width secondary button under the main one, worded "Skip", on both pages. It
  leads to Home; nothing is held back and the paywall never comes back by itself. The Home card
  moments of Plus v2 still apply once each.
- **Moments of wish** open the sheet only on a tap: the reading's "See Ourio Plus", a locked pack,
  a Plus coat or style in its picker, the recap's locked insights, the Shop and Settings rows. No
  screen opens by itself after onboarding, no push sells.

### Both phones, and the partner who has not answered

| Moment | Leo (answered first) | Mia (not yet) |
| --- | --- | --- |
| Leo finishes | "Your answers are saved. When Mia answers, you'll both see them side by side." | one push: "Leo answered the couple quiz. Your turn, whenever you like." The card on Us says "Leo answered. Your turn" |
| Waiting | the card: "Waiting for Mia's answers". No reminder button, no second push | nothing more |
| Mia is on a build without the quiz | "Mia needs the latest Ourio to answer." | — |
| Mia finishes | push: "Mia answered too. See your answers side by side." | side by side opens at once |
| Both answered | side by side, free; the reading if the pair has Plus, else its card | the same |
| Not paired yet | the quiz works; the card says "Invite your partner to compare" with the invite | — |

The partner's answers are never behind Plus. Answers can be changed until both have answered;
then they are locked, as in Who knows who. A pair can start the pack again from the report's
menu ("Answer again"), which clears both answers.

## Screens and copy

Copy is final English; `[Mia]` is the partner's name on this phone, else "your partner". Every
quiz and report page carries "For fun, not science." Built from the design system: `Screen` with
`PrimaryButton` and `SecondaryButton`, `Card`, `GroupedSection`, `Chip`; no new colours or fonts.

### Couple quiz card (Us tab)

| State | Title | Line | Button |
| --- | --- | --- | --- |
| Not started | Couple quiz | Ten questions about evenings, weekends, home and plans. See where your answers match. | Start |
| Mine done | Couple quiz | Waiting for [Mia]'s answers. | See my answers |
| Partner done | Couple quiz | [Mia] answered. Your turn. | Answer |
| Both done | Couple quiz | Same on 6 of 10. | Open |

### Quiz pages

- Intro: **"How alike are your answers?"** "Ten questions for each of you, answered on your own.
  You'll see where your answers match. It doesn't measure your relationship and it isn't a test of
  anyone's personality." Button "Start"; secondary "Not now".
- A question: the web quiz's question and options, a progress line "3 of 10", "Continue" and
  "Skip this one". A skipped question isn't compared.
- End: **"Your answers are saved"** "When [Mia] answers, you'll both see them side by side." Button
  "Done".

### Side by side (free)

```
┌──────────────────────────────────────┐
│  Couple quiz            For fun, not │
│                         science.     │
│  Same on 6 of 10                     │
│ ┌──────────────────────────────────┐ │
│ │ A free evening together. What    │ │
│ │ sounds best?               Same  │ │
│ │ You   A film or a series         │ │
│ │ Mia   A film or a series         │ │
│ └──────────────────────────────────┘ │
│ ┌──────────────────────────────────┐ │
│ │ How tidy do you like home?       │ │
│ │ You   2 of 5 (Lived in)          │ │
│ │ Mia   5 of 5 (Everything in its  │ │
│ │       place)                     │ │
│ └──────────────────────────────────┘ │
│  … all ten …                         │
│ ┌──────────────────────────────────┐ │
│ │ The reading                      │ │
│ │ Themes, where your answers       │ │
│ │ differ, and for each one         │ │
│ │ something to talk about and an   │ │
│ │ idea to try. With Ourio Plus.    │ │
│ │ [ See Ourio Plus ]               │ │
│ └──────────────────────────────────┘ │
└──────────────────────────────────────┘
```

No blurred or hidden text stands in for the reading: the card says what it holds. Without the
`plus` flag, or for a 13-17 while `plus-teens` is off, the card is not shown at all.

### The reading (Plus), sample

Leo and Mia, the web couple quiz, same on 6 of 10.

| Theme | Count | Line |
| --- | --- | --- |
| Evenings | 2 of 2 | You picture the same kind of evening. |
| Weekends | 1 of 2 | Your weekends overlap in part. |
| Home | 0 of 2 | You run home in different ways. Worth a look. |
| Plans | 2 of 2 | You'd plan a trip the same way. |
| Little things | 1 of 2 | Some of the small things land the same. |

Where your answers differ:

| Question | Leo / Mia | Talk about it | Try this |
| --- | --- | --- | --- |
| A whole free Saturday | Sleep in, a project at home / A long walk, a day trip | Which Saturday from the past would you happily repeat? | Make next Saturday half from each of your picks. |
| How does dinner usually happen? | We take turns / We cook together | What did dinner look like at home when you were growing up? | Try the other one's way of doing dinner for a week. |
| How tidy do you like home? | 2 / 5 | Which mess bothers you, and which do you not notice? | Pick one corner of home that stays the way the tidier one likes it. |
| Which small things are nice to get? | A coffee made for you / A note left somewhere | What small thing someone did for you do you still remember? | This week, give the other one the small thing they picked. |

Theme lines come from a fixed table (5 themes × all / some / none of their questions = 15 lines),
counted from the answers; no percentage, no type, no prediction, no invented statistic.

### What you get (onboarding, stage 2)

**"What's free, and what's Plus"**

- Free, for both of you: "Notes, drawings and photos" · "The widgets" · "Your cat and your room" ·
  "Games and the daily question" · "Your quiz answers side by side"
- Ourio Plus, one subscription for both: "The reading of your quiz" · "A parcel every month: choose
  any one thing in the Shop, yours to keep" · "Room for more: 12 pieces placed for you, 9 photos
  on the wall"

Button "Continue"; secondary "Skip". The Plus list grows only with what has shipped. Where `play-place` is
on for the pair, both lists and the Plus sheet's benefits gain "Every game in Play together, as
often as you like" (Plus) and "One game of each in Play together" (free).

### The Plus sheet / onboarding paywall

```
┌──────────────────────────────────────┐
│                                   ✕  │  (sheet only; onboarding has Skip)
│            Ourio Plus                │
│  One subscription. You both have it. │
│                                      │
│  ◎ The reading of your couple quiz   │
│  ✉ A parcel every month, yours to    │
│    keep                              │
│  ▦ Room for more pieces and photos   │
│                                      │
│ ┌──────────────────────────────────┐ │
│ │ ● Monthly                        │ │
│ │   $4.99 a month                  │ │  ← largest type on the sheet
│ ├──────────────────────────────────┤ │
│ │ ○ Yearly        [First week free]│ │
│ │   $39.99 a year                  │ │
│ └──────────────────────────────────┘ │
│ [       Start for $4.99 a month    ] │
│ [               Skip               ] │
│ Renews each month until you cancel.  │
│ Cancel any time in Settings > your   │
│ name > Subscriptions.                │
│ Restore purchase · Terms · Privacy   │
└──────────────────────────────────────┘
```

| Element | Copy |
| --- | --- |
| Monthly button | Start for $4.99 a month |
| Yearly, trial eligible | Start the free week |
| Under it, yearly with trial | Free for 7 days, then $39.99 a year from 11 December. Cancel before 11 December and nothing is charged. Renews each year until you cancel. |
| Yearly, no trial | Start for $39.99 a year · "Renews each year until you cancel." |
| Under the benefits, when the partner answered | Your answers side by side stay free for both of you. |
| Store not open | Not on sale yet (as built) |

Prices come from StoreKit's `displayPrice` in the buyer's currency; the dates from the trial's
length. Monthly is selected first. No "save", no per-month price for the yearly, no countdown, no
"most popular", no line about the partner waiting.

## States

| State | Sheet / report shows | Partner's phone |
| --- | --- | --- |
| Loading | the card's skeleton; the sheet's button disabled with a spinner | — |
| Offline | the last report kept on the phone, with "Offline. This is what you last saw."; the sheet: "Can't reach the App Store right now." with `RetryButton` | — |
| Pending approval (Ask to Buy) | "Waiting for a parent to say yes. You can close this; Plus turns on by itself when they do." (`PlusMachine.waiting`) | nothing |
| Teen waiting for consent (PermissionKit) | the reading card: "Plus needs a parent's OK first. Ask them" → the system ask; after sending: "Asked. It opens when they say yes." | nothing |
| Trial | the reading; Settings: "Free until 11 December, then $39.99 a year." | "[Leo] set up Plus for the two of you." |
| Active / ending / grace | as built (Plus v2) | `Shared`, no plan, dates or price |
| Ended | the reading card returns; side by side, chosen parcels and placed pieces stay | the same, with no message that the other stopped |
| Refunded | as ended; parcel rules of Plus v2 | the same |

## Data and routes

No response that app 1.0 decodes changes: `PlusResponse` and its `PlusState` cases, `GET
/v1/onboarding`, `GET /v1/flags` and the shop frame stay as they are. The quiz is new routes only,
so onboarding questions never reach 1.0.

**Contracts** (`packages/contracts/flows`, additive):

- question steps gain `talk` (a question to ask each other); the existing `prompt` is the idea to
  try. `validateFlow` requires `talk` on every question of a flow that has `readings`, so older
  versions keep their rules.
- a flow gains `readings`: per topic, the three lines (all / some / none).
- `PairReport.questions[]` gains `talk` and `idea`; `prompt` stays for the web.
- `quiz-pack`: `QuizPack` (a pack: questions with `talk` and `prompt`, readings, scoring),
  `PackSummary` with its `access`, `PairQuiz` (the questions as the app shows them, with no `talk`
  or `prompt`), `SideBySide` (the free part: counts and every question with both answers, from the
  caller's side) and `Reading` (themes with their line, the differences with `talk` and `idea`).
- `quiz-catalog`: `quizPacks`, the packs in order ([Packs](#packs)).

**Storage**

| Where | What | Kept |
| --- | --- | --- |
| D1 `quiz_answers` (new, `packages/backend/flows`) | user, flow slug, version, answers as option ids, answered at, locked | until the pair ends, "Answer again", or the account is deleted |
| D1 `account_age` (new) | user, band `13-17` / `18+` / `unknown`, source `onboarding` / `apple` / `none`, updated at | with the account |
| D1 `app_transactions` (new) | user, SHA-256 of the App Store `appTransactionId` | with the account |
| D1 `consent_rescinded` (column on accounts) | when Apple said a parent withdrew consent | with the account |

Answers are per account, not in the pair room, because an inviter answers before a pair exists.
The report is computed on each read and never stored.

**Routes** (signed in; `pair-report` off → 404):

| Route | Does |
| --- | --- |
| `GET /v1/quiz` | the catalog: every pack's summary with its `access` and both partners' progress, whether the pair has Plus, and `inOnboarding` |
| `GET /v1/quiz/packs/<slug>` | the pack's questions, my answers, the partner's progress (`none`, `answered`), `sideBySide` when both answered, `reading` only when the pair has Plus (the server checks Plus; the phone cannot unlock it) |
| `POST /v1/quiz/answers` | `{ pack, version, answers }`; 409 once locked, 403 for a Plus pack without Plus |
| `POST /v1/quiz/restart` | `{ pack }`: clears both answers of the pair, "Answer again" |
| `POST /v1/quiz/answers/delete` | `{ pack }`: deletes my answers |
| `POST /v1/age` | the Apple Declared Age Range result: band and `declaration` only |
| `POST /v1/app-transaction` | the app's signed `AppTransaction`, verified like transactions, stored as a hash of its id |

Pushes: a new thread `quiz`, sent only to devices whose app version has the quiz. Not built yet:
release 1 shows the partner's progress when the Us tab loads the catalog.

The routes live in `packages/backend/quiz`; `QuizAccessLive` in `platform` answers the flag, the
pair and Plus. A 403 (Plus pack without Plus) and a 409 (locked, or an older version) carry
`InvalidRequest`, so `ApiError`, which app 1.0 decodes, gains no case.
`RESCIND_CONSENT` arrives on the existing notification route ([Age](#age-work)).

## Flags

| Key | Kind | Default | Gates |
| --- | --- | --- | --- |
| `pair-report` | flag | off | the quiz routes, the Us card, the report. For an unpaired caller it counts only when on for everyone (as `web-claim`). The dev stage ignores it, as it ignores `plus`, so dev and the Labs TestFlight build have the quiz; the app shows the card only while `GET /v1/quiz` answers 200 |
| `onboarding-quiz` | flag | off | the quiz inside onboarding; same rule for unpaired callers, sent as `inOnboarding` |
| `onboarding-paywall` | experiment | `none` | variants `none`, `paywall`; targeting `pairedSince` and the new build's `minAppVersion`; primary metric: purchase started per pair within 7 days; guard metrics: paired-by-day-2 and day-7 `RoomOpened` |
| `plus-teens` | flag | off | whether a 13-17 account may see Plus at all; off → every `/v1/plus*` and the reading card answer as today (404). A kill reaches every app within 30 s, no build needed |
| `free-limits` | flag | off | the free limits for pairs formed after launch (`pairedSince`) |
| `play-place` | flag | off | the chest "Play together" in Release and `GET /v1/play`, `minAppVersion` 1.2; off, no game is locked ([games-in-room.md](games-in-room.md#flag)) |
| `plus` | flag (exists) | off | everything Plus; must be on for any of the above to sell |

## Events

Existing: `PaywallShown`, `PurchaseStarted`, `PurchaseCompleted`, `PurchaseFailed` (#1073, #1074).

| Event | Detail | New? |
| --- | --- | --- |
| `PaywallShown` | add places `onboarding`, `report`, `pack`, `coat`, `widget-style`, `recap`, `games-chest` (the rule is "id", so no server change) | details only |
| `PaywallSkipped` | the place; sent when the sheet closes or Skip is tapped with no purchase started | new |
| `WhatYouGetShown` | none | new |
| `QuizStarted`, `QuizFinished` | the pack's slug | new |
| `ReportOpened` | `side-by-side` or `reading` | new |

Each goes into `ClientEventName`, `clientEventRules`, [analytics.md](analytics.md) and
[privacy.md](privacy.md). **By age band:** the admin's Plus page joins the event rows (Basin) with
`account_age` and shows the paywall events per band (`13-17`, `18+`, `unknown`), hiding any count
under 5. A skipped age question is `unknown`, counted on its own and never folded into `18+`; a band
from Apple replaces the onboarding answer. privacy.md gains: the stored band and its source, the
app transaction hash, quiz answers, and the new events.

## Age work

Option C: 13-17 are offered Plus like adults, behind `plus-teens`. Under 13 onboarding already
stops. **`plus-teens` stays off until every row below is built and tested in the sandbox.**

| Need | How | Checked 2026-12-04 |
| --- | --- | --- |
| Age signal | `DeclaredAgeRange`: `AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in:)`, behind `if #available(iOS 26, *)` (target is 18.0); entitlement `com.apple.developer.declared-age-range`. Asked once, before the first Plus surface, only when the onboarding answer is 13-17 or skipped, or `isEligibleForAgeFeatures` (26.2+) is true | framework iOS 26.0; `isEligibleForAgeFeatures` 26.2; `requiredRegulatoryFeatures` and `RegulatoryFeature` (`declaredAgeRangeRequired`, `significantAppChangeRequiresParentalConsent`, `significantAppChangeRequiresAdultNotification`) 26.4. 26.5 returns one `confirmed` declaration for card or ID checks |
| Declined to share | where `declaredAgeRangeRequired` applies: no Plus surface; elsewhere the onboarding answer stands | — |
| Parental consent for a significant change | adding a subscription counts as significant. For a teen where the parental-consent feature applies: our one-line explanation, then PermissionKit `AskCenter` with `SignificantAppUpdateTopic` ("Ourio adds Ourio Plus, an optional subscription for the pair: $4.99 a month or $39.99 a year."). Plus stays hidden until approved. Adult-notification feature: `showSignificantUpdateAcknowledgment(in:updateDescription:)` | `SignificantAppUpdateTopic` and `AskCenter` iOS 26.2; `askSignificantChangePermission(for:permissionFlow:in:)` iOS 27.0. **Not verified:** the exact `PermissionQuestion` initialiser on 26.2 |
| Older systems | a teen on iOS below 26.4 is not offered Plus: the regulatory check doesn't exist there | rule ours |
| Consent withdrawn | `RESCIND_CONSENT` carries `appData.signedAppTransactionInfo`. The server verifies it, finds the account by the hashed `appTransactionId` the app sent (`AppTransaction`, iOS 18.4+ for the id), marks it, stops its pushes and hides nothing from the partner but its activity. Apple blocks the app's launch; billing stays with Apple. A later normal sign-in clears the mark | notification type and `appData` verified; **not verified:** whether consent can come back and how Apple says so. Test in the sandbox (26.2+) |
| Ask to Buy | `Product.PurchaseResult.pending`; the transaction arrives later in `Transaction.updates`; the calm state above | verified |
| Laws | Texas SB 2420 from 2026-06-04; Utah 2026-05-06 and Louisiana 2026-07-01 for new accounts; Brazil, Australia, Singapore 18+ downloads from 2026-02-24 | Apple news posts sg176nne, f5zj08ey |

Apple's age-assurance page asks to build with the iOS 26.2 SDK or later (26.5 for all of it). The
web quiz keeps its own rule ("from 16", no sale under 18): aligning it is an open question.

## Build plan

Small PRs; sizes are lines changed, roughly. Host = the pc, Mac = Xcode.

| # | PR | Size | Machine | Stage |
| --- | --- | --- | --- | --- |
| 1 | contracts: `talk`, `readings`, `SideBySide`, `Reading`, `PairQuiz`; the 10 `talk` lines and 15 theme lines in `couples-quiz.json`; tests | S, ~300 | host | 1 |
| 2 | backend: `quiz_answers`, the quiz routes, the Plus check on the reading, `pair-report` flag, `quiz` push, delete on unpair and account delete | M, ~600 | host | 1 |
| 3 | events and docs: `PaywallSkipped`, `QuizStarted`, `QuizFinished`, `ReportOpened`, `WhatYouGetShown`; analytics.md, privacy.md | S, ~150 | host | 1 |
| 4 | iOS: `FeatureQuiz` + `QuizInterface`: the Us card, quiz pages, side by side, the reading, `QuizMachine` with its transition table | L, ~1,200 | Mac | 1 |
| 5 | iOS: the Plus sheet's new copy and benefits, places `report`, Skip button, `PaywallSkipped` | S, ~250 | Mac | 1 |
| 6 | backend: `account_age`, `POST /v1/age`, `FlagContext.ageBand` filled, admin Plus page by band | M, ~500 | host | 2 |
| 7 | backend: `app_transactions`, `RESCIND_CONSENT`, `plus-teens` in `PlusGate` | M, ~400 | host | 2 |
| 8 | iOS: Declared Age Range, PermissionKit ask, AppTransaction report, the consent states | M, ~600 | Mac | 2 |
| 9 | iOS + backend: `onboarding-quiz`, `onboarding-paywall` in the registry and `Experiments`; quiz, What you get and paywall pages in `OnboardingFlow` | M, ~700 | Mac | 2 |
| 10 | landing: the web quiz's paywall copy (side by side is now free) and `talk` on the site. Not merged without the owner | S, ~100 | host | 2 |
| later | weekly recap ([weekly-recap.md](weekly-recap.md)) · widget styles · coats and wardrobe · a pack a month | each its own design | — | 2+ |

1, 3 and 6 can start at once; 2 after 1; 4 and 5 after 2; 7 after 6; 8 after 7; 9 after 4, 5
and 8. App Review notes for the build list every flag-gated surface (2.3.1), the shared
subscription and invite-only pairing.

## Decisions

The owner's answers, 2026-12-04 (11: 2026-12-29). They replace the questions below wherever the two differ.

| # | Question | Decided |
| --- | --- | --- |
| 1 | Onboarding paywall | only on a phone that is paired when it reaches the end of onboarding |
| 2 | Quiz length in onboarding | 5 questions there, the other 5 later in the Us tab |
| 3 | Answer again | yes: a pair can clear both answers and answer the same pack again |
| 4 | Release 1 | Plus is switched on with release 1: the reading, the parcel and room space |
| 5 | A pack a month | agents draft question packs, the owner approves them; the monthly pack starts only once there are subscribers |
| 6 | Hidden coats | fix the art of the three hidden coats rather than draw new ones |
| 7 | The web quiz | sells the reading; side by side is free. The web keeps "from 16" and no sale under 18 |
| 8 | Teen on iOS below 26.4 | no Plus |
| 9 | Adult with a 13-17 partner | may buy; the teen sees the reading only while `plus-teens` is on |
| 10 | Free limits | only new question packs; nothing free today is limited |
| 11 | Games in the chest (2026-12-29) | the unreleased games in "Play together" are Plus with the first game of each free, the mystery's first case in full; the chest ships in Release behind `play-place`; shipped games stay free ([games-in-room.md](games-in-room.md#ourio-plus)) |

`plus-teens` stays off until every row of [Age work](#age-work) is built and tested in the
sandbox.

### Packs

The quiz is a catalog of packs from the start (`quizPacks` in
`packages/contracts/flows/src/quiz-catalog.ts`). The first pack, the couples quiz, is free to
answer; every later pack needs Plus to answer, and the reading of every pack needs Plus
(`packAccess`). A pack has a slug, a version, a title, a card line, its questions with `talk` and
`prompt`, and a reading line per theme. Its version goes up when a question or an option changes,
and answers kept under an older version are not compared. Packs ship with the code: an agent drafts
one in a PR, the owner reads and approves the text there. Every pack keeps the topic bans of
[web-flows.md](web-flows.md#what-the-quiz-is-in-words).

## Open questions for the owner

Answered: see [Decisions](#decisions).

1. **Onboarding paywall only on a paired phone** (always the joiner, sometimes the inviter), as
   above? The alternative is a new per-account experiment unit, an extra backend PR (M) and
   partners in different arms.
2. **Ten questions in onboarding** is long. Keep ten with "Skip this one", or ask five there and
   five later in the Us tab?
3. **"Answer again"** for the same pack, or one answer per pack for good?
4. **Release 1's Plus** = the reading + parcel + room space. Enough to switch `plus` on, or wait for
   the weekly recap (release 2)?
5. **A pack a month** is a writing cost every month. Who writes it, and from which month?
6. **The three hidden coats** were hidden because they read badly on dark cards. Fix their art for
   Plus, or draw new ones?
7. **The web quiz** sells "both your answers side by side" as Plus. Change it to the reading, as in
   the app (PR 10)? And move the web from "from 16" to the app's option C, or keep it?
8. **Teen on iOS below 26.4:** no Plus, as proposed, or the onboarding answer alone?
9. **An adult whose partner is 13-17** (open since Plus v2): sell, with the reading shown to the
   teen only when `plus-teens` is on?
10. **Free limits:** which of the five, if any? The recommendation is question packs only.
11. Do the **monthly pack and weekly recap** belong in the age-rating answers (no new content
    category is expected)?
