# Web flows

**Status:** the flow contracts and the couples quiz are built (`packages/contracts/flows`); nothing
is served or deployed yet. Written 2026-11-29; the owner's decisions are at the end
([Decisions](#decisions)).

A **web flow** is a series of screens on ourio.app that leads a visitor from a first question to
a paywall and then into the app: the couples quiz is the first one. A flow is data: the owner
builds and publishes it in the admin panel, and the site renders it without a deploy.

The name is chosen so it cannot be confused with the admin's **Funnels** page
([admin.md](admin.md#funnel-builder)), which counts app events. A flow has **steps** and
**runs**; a funnel has steps too, but they are event names. In code a flow is `Flow`, never
`Funnel`; the analytics of a flow are its **step counts**, never a funnel.

It sits beside [subscription.md](subscription.md) (Plus v2 and its web checkout design, which
this page builds on), [privacy.md](privacy.md), [analytics.md](analytics.md),
[experiments.md](experiments.md) and [landing.md](landing.md).

## The flow the owner chose

```text
ourio.app/quiz/  →  questions  →  age  →  short result (free)  →  paywall  →  checkout (web)
                                                              │            │
                                                     "Not now: get the      ▼
                                                      free app" ──────►  success: claim code
                                                                            │
                                     invite your partner (link) ◄───────────┤
                                                                            ▼
                                                     the app: claim → Plus, the report in "Us"
```

1. **The quiz.** Ten questions a couple answers each on their own, about what they like to do
   together, how they spend an evening, what a good weekend is. Plain choices and scales. Then
   one question about age, which decides what the rest of the run may do ([Age](#age)).
2. **A short result, free, at once.** What the visitor said, read back plainly, and what the
   comparison will show once the partner answers. No score from one person's answers: there is
   nothing to compare yet, and inventing one would be a fake result.
3. **The paywall, straight after.** The offer is **the full pair report and Ourio Plus**, one
   subscription for the two of them, at the app's prices. A visible "Not now: get the free app"
   leads on without paying; nothing else is held back.
4. **Checkout on the web**, through a provider behind an interface ([Checkout](#checkout)).
5. **Get the app.** The success page gives a claim code and the App Store button, which copies a
   claim link first, as invite links already do ([onboarding.md](onboarding.md)). The app claims
   it on first open; the subscription lands on that account, and on the pair once there is one.
6. **The partner** gets a link to answer the same questions on the web. The link carries into
   pairing in the app ([Partner](#the-partner)). The report fills in when both have answered, on
   the web and in the app.

## What the quiz is, in words

The quiz is **a couple activity inside our software**: two people answer the same questions and
see where they agree. It is a game, like [Who knows who](who-knows-who.md), and it says so.

- Every page of a flow carries the line **"For fun, not science."** The intro says: "A quiz for
  the two of you. It shows where your answers match. It doesn't measure your relationship and it
  isn't a test of anyone's personality."
- **No personality types.** No "you are a Nurturer", no labels for a person, no "attachment
  style", no prediction about the relationship. The result names **answers**, not people.
- **No percentages that look like a measurement.** "You chose the same answer on 7 of 10
  questions" is a count anyone can check; "87% compatible" is not.
- **No horoscopes, signs, numerology** or anything that reads as fortune-telling.
- **No questions about sex, health, religion, politics, sexual orientation, money owed or
  violence.** These are special categories under GDPR (Art. 9) or plainly sensitive, and the
  quiz has no need for them. The admin editor refuses a step whose `topic` is not on the allowed
  list ([Schema](#the-flow-definition)).

This is also what the payment providers' rules ask for. Paddle's acceptable use policy
(paddle.com/support/aup, read 2026-11-29) bans "digital services associated with pseudo-science,
including … horoscopes, fortune-telling", lists "dating services/applications" under age-restricted
services, and bans "automated decision-making or categorization of people". It says nothing about
quizzes. Framed as above, the quiz is a feature of a software subscription, not a dating service,
not pseudo-science and not a categorisation of people. **Ask Paddle in writing before signing**,
with the quiz's intro and a sample report attached.

## The offer, and what it is worth

**The full pair report** is a Plus benefit. It exists in the app too, and the app sells it only
through Plus by In-App Purchase. What it holds:

- every question, both answers side by side, the matches marked;
- the agreement count per theme (evenings, weekends, home, plans, little things);
- for each place the answers differ, one conversation prompt and one idea to try together, drawn
  from what the app already has (the date catalogue, Pick tonight, the room).

The report is one report for one quiz. No new rounds or monthly content are promised, on the web
or in the app.

**Honestly, will it sell?** The case is weak and needs numbers before money is spent:

- Plus today is room perks: a parcel a month, more pieces placed, more photos
  ([subscription.md](subscription.md#plus-v2)). A web visitor has never seen the room. They are
  asked to pay for perks in an app they have not installed.
- The report is the one thing a quiz-taker understands at the paywall. It is worth something
  only once the partner answers, which the paywall cannot promise.
- Quiz-to-paywall flows elsewhere sell because the result is the product and is shown at once.
  Ours shows its value later and on another surface.

So: build the flow with the **mock provider only**, ship the quiz and the free path first, and
read the step counts (quiz starts, results, paywall views, "checkout started" on the mock, app
claims). Sign a provider only if the paywall's "continue" rate is worth it. My expectation,
unmeasured: the quiz brings installs more reliably than it brings web subscriptions, and its best
use may be the free path with the report sold inside the app.

## The flow definition

One Effect Schema, `@billet/contracts-flows/flow` (`packages/contracts/flows`), used by the admin
editor, the API that stores and serves flows, the public renderer's publish step and the tests. The
app reads only the answers, the short comparison and the report, which have their own schemas.

| Module | What |
| --- | --- |
| `flow` | `Flow`, its `Step`s, `Next` with branching `Condition`s, `Topic`, `Theme`, `Scoring` |
| `offers` | `OfferId` and the offers, whose plans are the app's `plusProducts` |
| `validate-flow` | `validateFlow`: the rules beyond the Schema, as a list of problems |
| `answers` | `Answer` (`Single`, `Multi`, `Scale`) and a run's `Answers` |
| `scoring` | whether an answer fits its question, `answersMatch`, `compareAnswers`, `nextStep` |
| `report` | `readBack` for the free result, `ShortComparison` ("7 of 10"), `PairReport` |
| `quiz-pack` | `QuizPack`, `PairQuiz`, `SideBySide`, `Reading`: the quiz as the app asks and reads it ([plus-pair.md](plus-pair.md#packs)) |
| `quiz-catalog` | `quizPacks`, the app's packs in order; the first is the couples quiz |
| `couples-quiz.json` | the first flow, with a `talk` line per question and its `readings` |
| `weekends-away-quiz.json`, `home-together-quiz.json`, `plans-ahead-quiz.json`, `little-things-quiz.json` | the app's Plus packs, written as flows so the same checks hold; the web publishes none of them yet |

- **Steps:** `Intro`, `Info`, the questions `SingleChoice`, `MultiChoice` and `Scale`,
  `AgeCheck`, `InvitePartner`, `Result`, `Paywall`, `Success` and `GetTheApp`, the end of every path. Each
  question has a `topic` and a `prompt`, the conversation starter the report offers where the two
  answers differ. A `Paywall` has two ways on: `paid`, where a finished checkout lands, and `skip`,
  the visible way on without paying, with its label.
- **Checked beyond its shape** by `validateFlow` (pure, tested on the couples quiz and edits of
  it):
  - step ids are unique, `first` exists and every way on names a step;
  - every step is reachable and no run can come back to a step, so every path ends at
    `GetTheApp`;
  - there is at least one question, a choice has two or more options with their own ids, and a
    multi choice's `min` and `max` fit its options;
  - a `Paywall`'s `paid` is a `Success` step, and its skip leads to `GetTheApp` or
    `InvitePartner`;
  - an `InvitePartner` comes after the questions, with none after it;
  - exactly one `AgeCheck`, after every question and before every `Result`, `Paywall`, `Success`
    and `InvitePartner`;
  - copy has no placeholder but `{partner}`, and `disclaimer` holds "For fun, not science.".

  A flow with problems is never published.
- **Branching** reads answers only: `Condition` is `Answered {step, option}` or
  `ScaleAtLeast {step, value}`, joined by `All`/`Any`. Its question must be the step itself or one
  asked before it, and the option or point must exist. Nothing branches on time, device or
  anything outside the run.
- **Topics** are a closed list (`evenings`, `weekends`, `home`, `plans`, `little-things`, `trips`,
  `future`); the
  Schema refuses any other, and `ageRule` can only be `from-16` ([Age](#age)).
- **Scoring** is deterministic and explainable. Two answers to a question match when:
  - single choice: the same option;
  - multi choice: they share `multiChoiceShared` options, or every option of the shorter pick;
  - scale: they are at most `scaleWithin` points apart (the quiz uses 1).

  Only questions both people answered, with answers that fit, are counted, overall and per topic.
  The free result reads answers back and holds no score; the Schema has no section that could hold
  one. A test pins the couples quiz's counts on a fixed pair of answers.
- **Copy** lives in the flow; `{partner}` is the only placeholder and reads "your partner"
  unless the person typed a first name, which stays in their browser and is never sent.
- **Theme** is one of the brand looks the landing already has (`warm`, `dusk`), mapped to the
  site's CSS variables; the editor offers names, not colours ([design-system.md](design-system.md)).
- **Offers** (`OfferId`) are defined beside `plusProducts`: today one, `plus-with-report`, with the
  app's two plans and prices. A flow cannot set a price.

## Versions: draft, publish, rollback

D1 tables in a new context, `packages/backend/flows`:

| Table | Holds |
| --- | --- |
| `flows` | slug, title, which version is live, the live variants and weights, created and changed by (Access email) |
| `flow_versions` | flow, version number, the definition as JSON, `draft` or `published`, saved by and when. A published version is never edited |
| `flow_changes` | every save, publish, rollback and variant change with before and after, as `flag_changes` |

- **Draft:** one draft per flow; saving checks it against the version it read (409 on a race), as
  flag saves do.
- **Publish** freezes the draft as version N after `validateFlow`, shows the step-by-step diff
  first, and makes N live. The public API serves the live version with a 60 s edge cache, so a
  publish reaches visitors within a minute without a deploy.
- **Rollback** makes an earlier published version live again. Nothing is deleted.
- A run keeps the version it started on to its end, so a publish never changes a run halfway.

## A/B variants

A flow's live state is one version or several published versions with whole-number weights
(`{ "v3": 50, "v4": 50 }`). The visitor is not identified, so assignment is per run:

- the first API call of a run gets a random 128-bit run token and the variant, drawn by weight;
- the token is kept **in the page's memory only**, not in a cookie or `localStorage`. Storing an
  identifier on the visitor's device for A/B testing is not strictly necessary and would need
  consent under ePrivacy Art. 5(3). A reload starts a new run, which the counts tolerate;
- results compare variants on the step counts below, with the panel's intervals and the "too
  few" rule. The primary metric is chosen when the test starts: "paywall continue per quiz
  start" or "app claim per quiz start".

## Age

The owner chose rule C, "from 16" (2026-11-29). It lives in code (`@billet/contracts-flows/age`,
`ageAccess` and `landingStep`, tested), and a flow names it as `ageRule: "from-16"`.

- **One neutral question:** "how old are you?" with four ranges, Under 13, 13 to 15, 16 to 17,
  18 or older, all alike. Nothing says which range passes; the labels are in code, so a flow
  cannot word them otherwise.
- **When:** after the quiz's questions, and before anything is stored or counted for the run,
  before any pixel, and before the result and the paywall. Until then the answers sit only in the
  browser's memory.

| Age | The run | Stored, with consent | Partner comparison | Paywall and checkout | Ad pixels and ad data |
| --- | --- | --- | --- | --- | --- |
| 18 or older | the whole flow | yes | yes | yes | only with consent |
| 16 to 17 | the whole quiz; the paywall is passed over to the partner step, then the free app | yes | yes | no | no |
| 13 to 15 | their own answers read back, then the free app | no, and no consent box | no, and nothing of their answers goes into a link | no | no |
| under 13 | ends at once with a kind page | nothing | no | no | no |

- **The partner page** asks the same question after the same questions, with the same table: a
  partner of 13 to 15 sees only their own answers, under 13 ends there.
- **At checkout** the provider's own 18+ tick still applies, stored with the subscription.
- **To check before shipping, with a lawyer** (none of this is a legal conclusion):
  - **Poland** (where the controller is): GDPR Art. 8 lets a member state set the age for consent
    to information-society services between 13 and 16. Poland has not set one, so it is taken as
    16 here. Check whether a bill lowering it has passed since.
  - **Our legal basis for 13 to 15:** nothing is stored and nothing leaves the browser, but the
    page still runs for them; confirm that showing their own answers back is fine without a
    parent's consent, in the EU and in the US.
  - **US state rules for minors:** the state laws on minors online (age assurance, minors' data,
    targeted ads to under-18s, the app-store age laws named in
    [subscription.md](subscription.md#thirteen-to-seventeen)) for 13 to 17 on the web. COPPA
    applies under 13, which the run turns away without keeping anything.
- **The app** keeps its own age rules ([subscription.md](subscription.md#thirteen-to-seventeen));
  bringing the Us card in line with "from 16" is part of PR 8.

## Step counts (analytics)

The rules of [analytics.md](analytics.md) and [admin.md](admin.md#what-it-has) hold: aggregates
only, no per-person timeline, no session replay, nothing under 5.

- **Nothing is counted before the age answer.** The browser holds the run's events and sends them
  only once the age question is answered, and only for 16 and over; 13 to 15 and under 13 send
  none. So drop-off before the age question is not measured beyond the page views below.
- `flow_step_days`: per flow, version, step, event and UTC day, a count. Events: `viewed`,
  `answered`, `left` (the page closed on this step, sent with `navigator.sendBeacon`), and for the
  paywall `continued`, `skipped`, `checkout-started`, `paid` (from the webhook), and
  `app-claimed`. No run token, no IP address, no user agent is stored with a count.
- `flow_option_days`: per step, option and day, how often each option was chosen. This is the
  only trace of answers in analytics, and it is never joined to a run.
- A run's token is held in a Durable Object only while the run lives (one hour of no calls),
  only to drop duplicate events; it is never written to D1.
- The admin's flow page draws the steps as a funnel-like chart from these counts and hides any
  count under 5, its share and the share after it.
- The landing already loads Umami for page views ([landing.md](landing.md)); flow pages send it
  the page view only, never an answer or a step event. It sets no cookie and is not an ad pixel.
  Ad pixels, if any are ever added, fire only after the age answer, only for 18 and over, and
  only with consent.

## Where the answers live (GDPR)

Relationship answers are personal data and can say a lot about two people. The design keeps as
little as it can, for as short a time as it can.

| Data | Where | Basis | Kept |
| --- | --- | --- | --- |
| Answers while taking the quiz | the browser's memory | — | until the tab closes |
| Answers for the result and the report | `flow_runs` (D1): run id hash, flow version, answers as option ids | **consent**, a tick on the result step: "Keep my answers so the report can compare them with my partner's and show them in the app". Unticked: the short result shows from memory and nothing is stored | 30 days unless claimed in the app; then moved into the pair's room and deleted from D1 |
| The partner's answers | the same, under the partner's own consent on their own page | consent | as above |
| The report in the app | the pair's room (Durable Object), like Who knows who's rounds | contract (the subscription) and consent | while the pair lasts; deleted with the room ([privacy.md](privacy.md)) |
| Checkout | the provider: email, name, address, card | contract | the provider's terms; we keep the provider's customer and subscription references only |
| Age range | the browser's memory, for the run; stored with the run only for 16 and over | consent (with the answers) | as the run |
| Adult at checkout | a tick "I am 18 or older" at checkout, stored as `true` with the checkout | legal obligation and contract | with the subscription row |

- **Minimise:** option ids only, never free text; no names sent; no email collected by us.
- **Delete:** the result and success pages have "Delete my answers now" (works with the run's
  claim token); a claimed run is deleted when the pair ends or the account is deleted; a support
  email path for the rest.
- **Privacy policy:** a new section for web flows before anything ships, in
  [privacy.md](privacy.md) and [legal/privacy-policy.md](legal/privacy-policy.md), and the
  provider as a processor (or, for a Merchant of Record, an independent controller of the
  payment data), with where it stores data.
- **Teens:** the [Age](#age) rule: 16 and 17 may keep their answers with consent and compare,
  but never pay; 13 to 15 keep nothing; under 13 ends the run with nothing stored. A claim from an app account that declared 13-17 is refused, and support
  refunds it.

## US rules to check

The main market is the US. These are the rules to read from their primary sources before the
paywall, the checkout and the privacy text are final. Nothing here is a legal conclusion, and none
of it is written from memory: each line names where to look.

**Auto-renewal and cancellation**

- **ROSCA** (Restore Online Shoppers' Confidence Act, 15 U.S.C. §§ 8401–8405): clear disclosure
  of the material terms before billing, express informed consent, a simple way to cancel. Still
  in force; the FTC enforces it case by case.
- **FTC Negative Option Rule** (16 CFR part 425): the 2024 "click to cancel" amendments were
  vacated by the Eighth Circuit in July 2025. The older prenotification text was restored with
  effect from 2026-02-12 (91 FR 6507), and an advance notice of proposed rulemaking was published
  2026-03-13. Read the current eCFR text and the Federal Register for any proposed rule since.
  Secondary sources (law-firm notes) are where this summary came from.
- **California Automatic Renewal Law** (Bus. & Prof. Code §§ 17600–17606, as amended): the
  disclosure next to the button, affirmative consent, an acknowledgement email with how to
  cancel, online cancellation, and the rules on trials and price changes. Read the statute as it
  stands now.
- **New York** (Gen. Bus. Law § 527-a) and the other states with automatic-renewal laws: the
  provider's (Paddle's) compliance notes and a current list from a primary source.
- **Who sends what:** as Merchant of Record, Paddle sends the receipts and the trial and renewal
  emails. Check that its emails meet the California acknowledgement and reminder rules, or add
  ours.

**Privacy**

- **State consumer privacy laws** (California CCPA/CPRA, Cal. Civ. Code § 1798.100 and on, and
  the other states' comprehensive laws): check each law's thresholds against Ourio's size, and
  whether relationship answers count as "sensitive" anywhere. Each statute's own text, not
  summaries.
- **Washington My Health My Data Act** and similar consumer-health laws: confirm the quiz asks
  nothing that reads as health data. The topic list above is meant to make the answer "no".
- **Children and teens:** the run turns away under-13s before anything is kept (COPPA), and
  13 to 17 never reach the paywall ([Age](#age)). Check the state app-store
  age-verification laws already named in [subscription.md](subscription.md#thirteen-to-seventeen)
  (Texas in force, Utah and California coming) for web sales too.
- **The privacy policy** must name what the web flow keeps, as in
  [Where the answers live](#where-the-answers-live-gdpr), for US readers as well as EU ones.

## The paywall and its wording

- **Prices are the app's:** $4.99 a month, $39.99 a year, the yearly with 7 days free when the
  provider says the buyer had no trial. One price is the largest text. VAT is included as the
  provider shows it.
- **Wording under the button, as in the app:** "Free for 7 days, then $39.99 a year from
  6 December. Renews each year until you cancel. Cancel any time in your account page or the
  link in your receipt; you keep everything you chose." Monthly: "$4.99 a month, renews each
  month until you cancel."
- **Never:** a countdown, "only today", a struck-out price that was never charged, a pre-ticked
  box, a hidden skip, a "your result is waiting" that holds the free result hostage, "cheaper than
  in the app", or any line telling someone to cancel an Apple subscription.
- **Cancel** is one link in every receipt and on the claim page, to the provider's portal. Account
  deletion in the app cancels a web subscription at the provider (already planned in
  [subscription.md](subscription.md#one-pair-entitlement-any-source)).
- **The DFA draft** (EU, not law) would ask for a reminder before a trial turns paid: send it
  anyway, through the provider's trial-ending email.

## Checkout

A service in `packages/backend/flows`, so no provider leaks into the routes:

```ts
export class CheckoutProvider extends Context.Service<CheckoutProvider, {
  /** A hosted checkout for one offer and plan; `reference` is our opaque checkout id. */
  readonly start: (input: {
    offer: OfferId; plan: PlusPlan; reference: CheckoutReference; adult: true;
  }) => Effect.Effect<{ readonly url: string }, CheckoutUnavailable>;
  /** Signature checked; unknown events are ignored, not failed. */
  readonly parseWebhook: (request: Request) => Effect.Effect<ReadonlyArray<CheckoutEvent>, BadSignature>;
  readonly cancel: (subscription: ProviderSubscriptionRef) => Effect.Effect<void, CheckoutUnavailable>;
  readonly portal: (subscription: ProviderSubscriptionRef) => Effect.Effect<{ readonly url: string }>;
}>()("flows/CheckoutProvider") {}
```

- `CheckoutEvent` is ours: `Paid {reference, subscription, period, trial}`, `Renewed`,
  `Cancelled`, `Refunded`, `Ended`. The webhook turns them into `plus_subscriptions` rows with
  `source: "web"` and `plus_periods` rows, so every Plus rule (one parcel a month, overlap, refunds)
  applies unchanged.
- **Only the mock is built**: `MockCheckout` serves a page on the dev API that looks plainly like
  a test ("Test checkout. No money moves.") with Pay, Fail and Cancel, and posts signed mock
  events to the webhook. Dev and local only; any other stage has no provider and the paywall
  says "Not on sale yet" with the free path.

**Provider comparison.** The main market is the US. Fees read 2026-11-29 from
paddle.com/pricing and stripe.com/pricing; my arithmetic, before sales tax or VAT, 1 zł taken as
$0.25. A seller in Poland pays Stripe's international card rate on a US card.

| | Paddle | Stripe Managed Payments |
| --- | --- | --- |
| Fee | 5% + $0.50 per checkout; "bespoke pricing" offered under $10 | card fee (3.25% + 1 zł for a US card from Poland; 1.5% + 1 zł for a standard EEA card) + 3.5%, + 0.7% Billing for subscriptions (the page does not say whether it stacks; assumed yes) |
| On $4.99 a month, US card | $0.75 (15%) | about $0.62 (12%) |
| On $39.99 a year, US card | $2.50 (6%) | about $3.23 (8%) |
| Merchant of Record | yes: it collects and files US sales tax | yes, with Billing for subscriptions, from Poland |
| Rules to check | AUP: dating, pseudo-science, categorisation of people (above) | digital products only; subscriptions only through Checkout or Payment Links |

For comparison Apple keeps 15% (Small Business Program): $0.75 and $6.00. The web saves money
only on the yearly plan.

**Recommendation: Paddle.** It is cheaper on the yearly plan with US cards, it is the Merchant of
Record for US sales tax, and the monthly gap can close with the bespoke pricing it offers under
$10. Before signing: ask for that pricing and for a written OK on the quiz under its AUP. Stripe
Managed Payments stays the alternative; the `CheckoutProvider` interface makes either one a
single new layer, and only the mock is built.

## How a web buyer gets Plus in the app

The buyer may have no account and no partner. No user id, pair id or email goes in a URL.

1. **Checkout** carries only our `CheckoutReference` (random, opaque) in the provider's custom
   data.
2. **Success page** (`/quiz/<slug>/done/`): a **claim code** (10 symbols, the invite alphabet,
   30 days, only its SHA-256 stored), shown once with Copy. The App Store button copies the claim
   link `https://<api host>/c/<code>` first, as invite links do.
3. **The app** sees the claim link on the clipboard (`detectPatterns`, no paste prompt) on the
   welcome screen and offers "Continue with your quiz"; in Settings there is a neutral "Have a
   code?" row, which also takes invite codes. Neither names the web, a price or a checkout: a
   code entry is access to something already bought, which 3.1.3(b) allows.
4. **Claim** (`POST /v1/flows/claim {code}`) binds the web subscription to the account (the
   first account to claim keeps it, as for Apple transactions), moves the run's answers into the
   account and, once paired, into the pair's room. Plus is then a pair entitlement as today.
5. **Lost code:** the provider's receipt email carries the claim link (set as the checkout's
   success URL and in the receipt's custom text, which both providers support), and the buyer
   can also sign in with Apple on the success page to bind it at once
   ([subscription.md](subscription.md#web-checkout-design-only-not-built)).

## The partner

- The `InvitePartner` step makes a **partner link** `https://ourio.app/quiz/<slug>/p/<token>`
  (random, 30 days, hash stored), shared through the system share sheet. Its page asks the same
  questions with its own consent tick and shows the short comparison for free: "You matched on
  7 of 10". The full report stays with Plus.
- **Into pairing:** when the buyer claims in the app, the server creates the buyer's ordinary
  invite and ties it to the partner link. The partner's page then shows "Join in Ourio" with the
  invite code; its App Store button copies the invite link first, so the app's existing
  "Join with the copied invite" path pairs them ([onboarding.md](onboarding.md)). Invites still
  live 24 hours; the partner page asks the server for a fresh one each time it opens, only while
  the buyer has no partner.
- Before the buyer claims, the partner page says "Get the app" and pairs later the normal way.

## The report in the app

- **Where:** the Us tab, a "Couple quiz" card under the profile (`ProfileOpened` already counts
  visits). It shows the short comparison to every pair that did the quiz, and opens the full
  report with Plus.
- **In-app quiz:** the same flow's question steps, rendered natively (choices and scales only),
  so a pair who never saw the site can take it. The app gets the live flow's questions from
  `GET /v1/flows/<slug>/questions`, with a bundled copy as a fallback, as the guess catalogue does.
- **Sold by IAP:** in the app the report is behind Plus, bought through StoreKit like every Plus
  benefit. The Plus sheet lists "The full quiz report" among the benefits. The app never mentions
  a web price, the site or a checkout. **This stays the plan unless the owner decides otherwise.**
- **What Apple allows today** (read 2026-11-29): the App Review Guidelines exempt the US storefront
  from the anti-steering rule. 3.1.1(a) bars links and calls to action towards other purchasing
  "in all other storefronts, except for the United States storefront, where this prohibition does
  not apply", and 3.1.3 says the same. This follows *Epic v. Apple*. The Ninth Circuit (No.
  25-2935, 2025-12-11) upheld the contempt finding and the ban on restricting US links. It
  allowed Apple a commission on linked-out purchases limited to the costs of coordinating them,
  and left the district court (N.D. Cal. 4:20-cv-5640) to set that commission. The Supreme Court
  granted Apple's petition on 2026-06-30, limited to question 1 (docket 25-1311). Argument is set
  for 2027-01-11, and Justice Kagan denied a stay of the district court's proceedings on
  2026-08-13. As of 2026-11-29 I found no order setting the commission. **To verify before any
  decision:** the district court docket, Apple's current US external purchase terms on
  developer.apple.com (the page I fetched did not carry them), and the Supreme Court's decision
  once it comes. The 9th Circuit opinion itself could not be fetched (Justia refused); its
  holding above comes from the docket and law-firm summaries.
- **So a US link-out is possible later**, and cheaper than IAP once the fee is known. It is
  outside this plan: it would need the owner's decision, Apple's current terms and its own
  review-notes text.
- **App Review notes** describe the card, the code row as access to a purchase made elsewhere,
  and that the report is also sold in the app.
- A declared 13-17 account sees no card, as it sees no Plus.

## The public runtime: Astro or Effect UI

| | Astro page + a small renderer island | Effect UI with its server rendering |
| --- | --- | --- |
| First paint, indexable | static HTML from the landing's build, its critical CSS, already tuned (under 15 KB) | server-rendered by a Pages Function, then hydrated |
| JavaScript on the phone | the renderer alone: plain TypeScript, no framework, a few KB | the framework plus Effect: the spike's admin page is the measure ([Spike](#spike-effect-ui-in-the-admin)) |
| Publishing without a deploy | the island fetches the live flow from the API | the function fetches it on the server |
| Risk | none new | an experimental preview from a snapshot, on the public site |
| Shared with the admin's preview | the same renderer runs in the editor's preview frame | the same components |

**Recommendation: Astro.** The intro of each flow is a normal Astro page with its own SEO copy
(the questions-to-ask pages show this works), marked up for the quiz; the steps after it are a
`noindex` renderer island of plain TypeScript that takes a flow already checked by `validateFlow`
on publish, so the browser needs neither Effect nor the Schema. The admin's preview loads the same
island in a frame. Effect UI stays in the admin, where its weight does not matter and the shared
Schemas pay off.

Every push to `main` that touches `apps/landing` deploys the public staging site, so the landing
PR is not merged without the owner's word, and until then it is seen only on a branch preview.

## The admin editor

A new **Web flows** page in the Effect UI admin (after the foundation, below):

- **List:** each flow, its live version or variants, quiz starts and app claims over 30 days.
- **Editor:** the steps as a sortable list (`SortableList` from the kit), a form per step kind,
  the branching rules as a small table, scoring per question, copy fields with a character count,
  the theme by name. Saves a draft against its version.
- **Preview:** the public renderer in a frame beside the form, fed the draft from the admin API
  (`GET /admin/api/flows/<slug>/draft`), at a phone width and a desktop width; "Run through"
  answers at random to walk every branch.
- **Check:** `validateFlow`'s errors listed by step; Publish is disabled until there are none.
- **Publish and rollback** with a diff, after a confirmation; **variants** with weights and the
  primary metric; **Results:** the step counts per variant, "too few" under 5.
- Writes need the panel's origin and Access, as every admin write; each is a row in
  `flow_changes`, shown in the Audit log.

## Spike: Effect UI in the admin

Done on branch `feat/admin-effect-ui` (2026-11-29), not merged. Effect UI
(`Effect-TS/ui`, MIT, created 2026-11-15, 427 commits in its first two weeks) is pinned at commit
`1b89db4`.

- **effect 4.1.1 → 4.1.7** (with `@effect/sql-d1` and `@effect/sql-sqlite-do` 4.1.7) needed no
  code change. The whole TypeScript suite on the pc: 75 tasks, 74 green; the one red was a
  5-second timeout in `api-fetch.test.ts` while the pc ran every suite at once, and the file
  passes alone (295 of 295, twice). The root's Alchemy tooling stays on effect 4.0.6.
- **One real page:** Flags in `packages/backend/admin-ui` (Vite 8.3.5, the catalog's), the table
  with sort and search, a detail page with the configuration form, field-by-field review, save
  against the version (409 handled) and a refetch after the save. The form is checked with the
  same `FlagConfig` Schema the Worker uses, imported from `@billet/backend-flags`. Clicked
  through in a browser against a stand-in API under the Worker's exact CSP: list, detail, a
  refused value, review, save, version 3 → 4.
- **Served the way the Worker can:** `vite build`, then `scripts/embed-assets.mjs` turns `dist/`
  into one module. `admin-fetch.ts` serves `/admin/*` after the Access check, with the same headers and CSP; any route the panel draws
  gets its page, a missing hashed file is a 404. `admin-fetch.test.ts` covers it (56 tests green
  in workerd).
- **Bundle:** 373 KB of JavaScript, **127.5 KB gzipped**, for one page; CSS 2.9 KB. The whole old
  panel is 158 KB of script, 43 KB gzipped. More pages add little (the framework and Effect are
  most of it) and can be split with `Component.lazy`. Fine behind Access; too heavy for the public
  quiz.
- **Built by hand:** the table (the kit has none), sorting and search, the diff, the embed step
  and the Worker route. The analytics pages will need a small SVG chart module (sparklines,
  bars, the retention grid); the kit has no chart either. Schema errors arrive as a raw `Cause`
  and need a formatter.
- **What broke:** the docs' short form `h.p("text")` works only on a bare element, not after
  `.class(...)`; a Command's mode is `concurrent`, `switch` or `queue`; a Command body may need
  only framework services, so `HttpClient` is taken when its layer is built. `BrowserRouter`'s
  route announcer hides itself with a `style` attribute, which `style-src 'self'` blocks: a rule
  in the stylesheet hides it instead (worth an upstream issue). pnpm warns about unmet
  `@effect/*` peers, as the README says.
- **If pkg.pr.new drops the snapshot:** nothing happens to us. The two tarballs are committed in
  `vendor/effect-ui/1b89db4/` (2.8 MB) with their source and SHA-256, the package depends on
  them with `file:`, and the lockfile holds their integrity. A bump is a new folder in one PR.
- **Verdict: go for the admin**, behind `/admin/next/` until parity. The shared Schemas and
  `HttpClient` make the panel one codebase with the Worker, and an internal tool can live with a
  preview's churn. **Fallback** if it stalls or breaks: keep the same package, Vite and Schemas,
  and render with plain DOM functions as `web/app.js` does today; the queries and commands become
  ordinary Effects. **No-go for the public site**, for its weight ([runtime](#the-public-runtime-astro-or-effect-ui)).

## Plan

Each PR stands alone and can go to a different agent. The admin part (PRs 2, 3a–3c and 9) is
done: the Effect UI panel is the one at `/admin`, `/admin/next/…` redirects to it, and the old
`web/` panel is deleted ([admin.md](admin.md#how-it-is-built)).

| PR | What | Depends on | Machine |
| --- | --- | --- | --- |
| 1 | `effect` 4.1.7 and `@effect/sql-*` 4.1.7 in the catalog; the whole TypeScript suite | — | host |
| 2 | Admin UI foundation: `packages/backend/admin-ui` (Vite, Effect UI from vendored tarballs), the shell, routing, the table and the form patterns, the Worker serving `/admin/next/*` after Access, Flags at parity | 1 | host |
| 3a | Pages: Overview, Trends, Retention, Funnels, Feature usage, In the app (needs a small chart module: SVG sparklines, bars, a grid; the kit has none) | 2 | host |
| 3b | Pages: Experiments, Pairs, Maintenance, Audit log | 2 | host |
| 3c | Pages: Shop (with the picture upload), Purchases, Economy, Reports, App Review | 2 | host |
| 4 | `packages/contracts/flows`: the Flow schema, `validateFlow`, scoring, the report schema, fixtures; the couples quiz as the first flow's JSON | — | host |
| 5 | `packages/backend/flows`: D1 tables, admin routes (draft, publish, rollback, variants, counts), public routes (live flow, run, events, consent, result, partner link, claim), `CheckoutProvider` with `MockCheckout`, the webhook into `plus_subscriptions` | 4 | host |
| 6 | Admin Web flows page: list, editor, preview, publish, results | 2, 4, 5 | host |
| 7 | Landing: `/quiz/<slug>/` intro pages and the renderer island, privacy and terms sections. **Not merged without the owner** | 4, 5 | host |
| 8 | iOS: claim link and "Have a code?", the Us card, the in-app quiz, the report behind Plus | 5 | Mac (Xcode) |
| 9 | Parity check, move the new admin to `/admin`, delete `web/` and `build-assets.mjs` | 3a–3c | host |

PRs 1, 2 and 4 can start at once; 3a–3c in parallel after 2; 5 after 4; 6, 7 and 8 in parallel
after 5. No provider account, key or payment in any of them.

### PR 5 as built

- Routes are `flowRoutes` in `@billet/contracts-flows/web-api`. Every token (run, partner link,
  checkout reference, claim code) travels in a body, never in a path, and D1 keeps only its
  SHA-256. The one path token is the mock checkout's reference, on dev only.
- The `web-flows` flag gates every public route: 404 unless it is on for everyone (running, not
  killed, default `on`). It ships `draft`, so nothing is reachable. The admin routes sit behind
  Access and are not gated.
- Repeated events are dropped through `RunEventGate`, on the colo's Cache API, not a Durable
  Object: best effort, a run that changes colo can count one event twice.
- A draft saves with problems listed; publish refuses it until `validateFlow` passes.
- The checkout's success page reads the result and the claim code by the checkout reference,
  since the run token does not survive the provider's redirect.
- `MockCheckout` is served only where dev tools are (dev). It signs its webhook with a key made
  per request, so nothing outside the Worker can forge a payment. Other stages answer Not on sale.
- A claim writes `plus_subscriptions` with `source: "web"` and a `plus_periods` row per period;
  the first account keeps it, and an account that declared itself under 16 is refused.
- Not yet: tying the partner invite to the run, moving answers into the room (PR 8), and the
  provider's cancel and portal links.

### PR 7 as built

- `apps/landing/src/quiz/`: the renderer is plain TypeScript (about 8 KB gzipped). It imports
  only types and the Effect-free modules of `@billet/contracts-flows` (`steps`, `age-rules`,
  `read-back`), so the browser loads neither Effect nor the Schema; the Worker checks every request.
- Pages are built only with `WEB_FLOWS_API` set ([landing.md](landing.md#the-couple-quiz)); each is
  `noindex`. The intro's first paint is the bundled flow; the steps are the version the run drew.
- The partner token travels after `#`, so no server or log sees it. The run token stays in the
  page's memory; a restart is a new run.
- Step counts wait in the page until the age answer and are sent only from 16; under 16 they are
  dropped. The consent box keeps the answers at once, and unticking it deletes them.
- The paywall asks "I am 18 or older" before the checkout; Not on sale shows its notice and the
  skip. The success page asks for the claim code, retrying while the webhook is on its way, and its
  App Store button copies the claim link (`<api>/c/<code>`) first, which the app looks for on its
  first open; "Copy the code" copies the bare code for typing in.
- Not yet: the full report on the site, a per-flow intro
  page with its own SEO copy, and owner sign-off on the privacy and terms sections.

### PR 8, the claim code, as built

- A second flag, `web-claim` (draft), opens the app's side: `GET /v1/flows/claim` answers 204 to a
  signed-in caller when both flags are on for everyone, else 404, and `POST /v1/flows/claim`
  needs both too. Flags are per pair and a buyer may have no partner, so the app asks this route
  rather than reading its flags.
- `GET /c/<code>` on the API redirects to the App Store (302, no-store, noindex, no referrer) and
  is not in the association file, so it never opens the app: it is clipboard text and a
  receipt-email link, not a universal link.
- The app (`ClaimMachine`, `ClaimSheet` in `FeatureShop`) asks the route each time it comes to the
  front signed in. When open, Settings shows a "Have a code?" row (claim codes only, not invite
  codes), and after onboarding the same sheet opens by itself once if a link is on the clipboard.
  The field takes a code in any case or grouping, or a pasted claim link.
- Not yet: the welcome screen's "Continue with your quiz", moving answers into the room, the Us
  card and the report.

## Decisions

Taken 2026-11-29. The owner decided how things are sold: **in the app everything is sold through
Apple only, with no external link; the website sells through Paddle**, behind the provider
interface, with only the mock checkout built until a Paddle account exists. Decisions 1-4, 6 and 7
were accepted as recommended, and 7 was later replaced by the age rule "from 16". Decision 5 is answered by the provider choice above; asking Paddle for
pricing and a written OK on the quiz is still to do. Decision 8 is settled: no link-out from the
app.

1. **Go or no-go on Effect UI for the admin** (the spike's verdict is below), and on vendoring
   its tarballs in the repo. **Accepted.**
2. **The quiz's free result** is one person's answers read back, with no score, until the partner
   answers. **Accepted.**
3. **The paywall's skip** ("Not now: get the free app") stays visible. **Accepted.**
4. **The partner's comparison** ("7 of 10") is free on the partner's page; the full report is Plus.
   **Accepted.**
5. **Provider:** the lean is Paddle. Ask it for bespoke pricing under $10 and a written OK on the
   quiz before anything is signed? **Paddle chosen**; the two asks are still open.
6. **Consent to keep answers** is an unticked box on the result step; without it there is no
   report later. Accept the lower report rate this costs? **Accepted.**
7. **18+ for the whole flow**, not only the checkout. **Replaced** on 2026-11-29 by rule C, "from
   16" ([Age](#age)).
8. **US link-out from the app:** stays out of the plan (IAP only) until you decide otherwise, once
   Apple's fee on US link-outs is known? **Settled: the app sells through Apple only.**
