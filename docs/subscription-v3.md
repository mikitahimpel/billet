# Subscription v3: what Ourio could honestly charge for

Research and a proposal, written 2026-12-03. Nothing here is built. It does not replace
[subscription.md](subscription.md) (Plus v2, built behind the `plus` flag, off); it argues for
what to do instead. Policy for coins stays in [economy.md](economy.md), the payment mechanics in
[payments.md](payments.md), the quiz and web checkout in [web-flows.md](web-flows.md).

## The short answer

1. **Plus v2 sells furniture for a room, and nobody pays a monthly fee for furniture.** The owner
   would not buy it, and the doc itself says the case is weak. The research agrees: in couples
   apps, people pay for something about *them*, not about the app's world.
2. **What Ourio has that no catalogue can match is the pair's own record**: every note, drawing,
   photo, quiz answer, guess, date and streak day. Today it is a feed and a six-slot wall, and
   "nothing comes back" ([gameplay-vision.md](gameplay-vision.md)). A made object from that
   record, a **book of the two of you**, is the one thing a couple would buy that takes nothing
   away from them.
3. **Recommendation: sell the Book of Us, one purchase per book, not a subscription.** $9.99 for
   the finished digital book, a printed copy later. Everything else stays free, and a monthly
   recap is added for free because it fixes a product gap.
4. **Be blunt about money.** With under 1,000 active pairs, every option on this page earns
   **hundreds of dollars a year, not thousands** ([Numbers](#numbers)). A subscription is not
   worth building now. Sell something now to learn whether pairs pay at all, and choose the thing
   that also makes the app better to keep.
5. **Test before building**: one honest "would you want this, at this price" card in the Us tab,
   with two price arms through the existing experiments, plus turning on the coin packs that
   are already built ([Test](#test-before-building)).

## What Ourio has today

From the repo (README, architecture.md, subscription.md §1, gameplay-vision.md, the feature
targets in `packages/ios/features`):

| Area | What a pair has | Paid today |
| --- | --- | --- |
| Notes, drawings, photos | Unlimited, to the partner's widget; Moments feed and a 6-slot wall | nothing |
| Widgets | 16 widget and control kinds, a Live Activity | nothing |
| The room | Living room, bedroom, corkboard; the cat as scenery; 12 Shop pieces | pieces cost coins |
| Games for two | Who knows who (daily, 150 questions), Draw and guess, Pick tonight, care games; puzzles, Mischief, story episodes behind flags | nothing |
| The couples quiz | Built as a web flow; in-app quiz and full pair report planned as Plus | report planned as Plus |
| Streak, lists, dates, wishes, calendar | Love streak with one restore in 30 days | nothing |
| Coins | Earned slowly; packs built, `payments` off | packs, off |
| Plus v2 | Monthly parcel (one Shop piece), Plus collection, 12 placed pieces, 9 photos | $4.99/mo, $39.99/yr, off |

Gaps that matter for pricing: there is **no recap, no "on this day", no album and no export**
of a pair's own content. The app is new (1.0 went to review on 2026-11-17), so most pairs have
weeks of history, not a year.

## What the market shows

Full list in [Evidence](#evidence). Prices are US App Store, read 2026-12-03.

| App | Price | Free | Paid | Pair covered |
| --- | --- | --- | --- | --- |
| Paired | $14.99/mo; $39.99–$74.99/yr | daily question | programs, library | yes, while paired |
| Lasting | $11.99–$29.99/mo | 5 sessions | full library | yes, "two users" |
| Agapé | $9.99–$14.99/mo; lifetime $199.99 | thousands of questions | premium categories | not stated |
| Lovewick | $9.99/mo, $29.99/yr | now 1 question a day (was 12) | no daily cap | not stated |
| Between | $2.99/mo; lifetime $26.99; sticker packs | chat, photos, calendar | themes, HD media, no ads | yes |
| TwoGether | $4.99/mo, $34.99/yr | not stated | lists, calendar | yes |
| Cupla | $4.99–$7.99/mo, $34.99–$44.99/yr | basic calendar | month view | yes (UNVERIFIED) |
| Raft | $2.49/mo, $18.99/yr | shared calendar | not named | not stated |
| Widgetable | $1.99–$4.99/mo, $19.99/yr; pet food, eggs | widgets, shared pet | all widgets | not stated |
| Locket Gold | about $4/mo | widget, sending, history, monthly recap | friends cap lifted, streak restore, themes | personal |
| Love Nudge | $9.99 once | the app | learning content | n/a |
| Day One | $49.99/yr Silver, $74.99 Gold | unlimited journals, 1 photo/entry | media, sync, 25–35% off books | personal |
| FamilyAlbum | $5.99/mo, $59/yr | unlimited storage | free photobook shipping, more | family |
| Finch | about $34.99–$69.99/yr | "all essential features" | cosmetics, extras | personal |

What it says:

- **Two belts.** Coaching and question libraries charge $10–15 a month; widgets, pets and
  cosmetics $2–5. Ourio's free core is already richer than most of the second belt's paid tier.
- **One pays, both get** is the norm, and its failure is the top complaint: "it charged my
  husband and I separately" (Paired), "the subscription is only good for ONE partner" (Beloved).
- **The angriest reviews are about trials and shrinking free tiers**: auto-moved to yearly
  ("boom! $60 is gone!"), charged as the trial ended, "I have to pay to get the features I used
  to get" (Lovewick), "pay to see my partner's answers" (Beloved).
- **What reviewers praise is a generous free version and a fair price for two**: "this one has a
  free option which still allows us to enjoy a lot of the perks!" (Couply); "it's $12 for both
  you and your partner, not per person" (Lasting).
- **Keepsakes sell per item.** Day One, Chatbooks, FamilyAlbum and Tinybeans sell printed books
  at per-book prices; the subscription only discounts or ships them free. No example of a PDF
  yearbook sold as an in-app purchase was found.
- **Locket**, the closest widget-first app, earns half from ads and half from Gold, and keeps
  history and the monthly recap free. It sells streak restores, which Ourio has ruled out.
- No couples app publishes a conversion rate. Benchmarks: freemium apps convert about 2% of
  downloads by day 35, hard paywalls about 11% (RevenueCat 2026). Yearly plans keep 44% after a
  year, monthly 17% (RevenueCat 2025).

## The options

Each is judged against the owner's rules: nothing core held back, honest, one purchase for the
pair, Apple IAP in the app, the cat is scenery.

| | Would a couple pay? | Apple | Risk of looking dishonest | Build | One-month test |
| --- | --- | --- | --- | --- | --- |
| **(a) Keepsake: the Book of Us** | **Likeliest.** Gift-shaped (anniversary, Valentine's, holidays), about *them*, nothing like it in couples apps | Digital book: IAP (3.1.1). Printed copy: physical good, **must not** use IAP (3.1.3(e)); Apple Pay or a card | Low, if viewing, history and a plain export stay free and the book is a made object | Medium (digital); large (print) | Us-tab card, two price arms; share of pairs saying yes |
| (a′) Full history, search, export as paid | Some, but it is their own data | Allowed | **High**: "paying for your own memories"; a plain export is owed anyway (GDPR Art. 20) | Small–medium | Not worth testing |
| (b) Depth: more quiz rounds, monthly challenge, new games, deeper pair report | Paired and Lasting prove couples pay for content, at $10–15/mo | Subscription fits 3.1.2(a) "ongoing value" | Medium: locking rounds next to free ones is the Lovewick and Beloved complaint; a team of two must ship monthly | Large, and never finished | Paywall on a second daily Who-knows-who round; but it breaks "games are free" |
| (c) Room and look (Plus v2: parcels, pieces, space) | Few: the owner would not; cosmetics belt is $2–5 | Fine | Low | Built | Turn on `plus` for a share of pairs |
| (d) Lifetime or one-time pass | Some like it (Halide: 39% of revenue from pay-once) | Non-consumable IAP; must restore | Low | Small on top of a subscription | Only meaningful with a subscription to compare |
| (e) Tip jar or supporter tier | Very few; no developer publishes tip income | Allowed (3.1.1 tips) | None | Small | Count tips per 100 pairs |
| (f) Free, coin packs only | A few, up to the catalogue's $27 a pair | Built, consumables | Low | Built, flag off | Turn `payments` on |

Why (a) and not the others:

- It is the only option where **the thing sold grows from what the pair already does**, so it
  gains value with time instead of needing the team to make content every month.
- It does not split the app: nothing that works today gets a lock, and the partner who did not
  pay loses nothing.
- It fixes a real gap. A free monthly recap ("Our November") gives the app something that comes
  back, which today it lacks; the book is its paid, finished form.
- It is the one purchase that works as a **gift between partners**, which is how couples apps
  already describe "one pays, both get".
- It does not touch the cat: the book is the pair's notes, drawings, photos, answers and dates.

Its weakness, stated: Ourio is new. A pair that joined in November has a thin book until
spring. That sets the timing ([Package](#recommended-package)).

## Recommended package

**The Book of Us.** One purchase per book, for the pair.

| | |
| --- | --- |
| What it is | A designed book of the pair's time together: their notes and drawings as written, the photos, Who-knows-who rounds they got right and wrong, quiz answers side by side, dates matched and rated, streak milestones, the room as it looked. In the app (page through it together) and as a print-quality PDF |
| Editions | "Our first months" (at 60+ days together), then one per year at the pair's anniversary and an optional year-end edition. Each is its own purchase |
| Price | **$9.99** per digital book (test $7.99 against $14.99 first). Printed hardcover later at about $35–45 through a print partner, paid outside IAP, digital book included |
| Who it covers | The pair. Either partner buys; both see it; the server records it for the pair, like coins |
| Trial | **None needed.** Every pair sees a free preview of the first four pages, made from their own content. That is a truer trial than seven days |
| What stays free | Everything there is today: every note, photo, drawing, game, widget, streak; the full feed and wall; a **free monthly recap card** ("Our November": counts, three highlights, one photo); a plain data export (zip) |
| Where it is offered | A "Your book" card in the Us tab; one dismissible Home card on three dates only (60 days together, the anniversary, early February), each once. Never in a push, game, widget or onboarding, never as a screen that opens itself |
| On deletion of the pair | The PDF they downloaded is theirs; the in-app copy goes with the pair's data |
| Not offered to | Declared 13 to 17 accounts, as with Plus |

Apple notes:

- Digital book: a **consumable** IAP (`com.ourio.app.book`), redeemed by the server against one
  edition for one pair, as packs are redeemed for coins. Restore comes from the server record.
  Confirm with App Review that a consumable may deliver a generated book; the fallback is a
  non-consumable per edition.
- Print: 3.1.3(e) requires non-IAP payment for physical goods. In the US storefront a link-out
  is also allowed for digital goods since *Epic v. Apple*; the commission on link-outs was still
  being set by the district court (UNVERIFIED as of 2026-12-03). Paddle stays the later web
  provider for digital purchases per [web-flows.md](web-flows.md).
- No subscription means no 3.1.2 "ongoing value" question and no trial-conversion complaints.

What happens to Plus v2: **keep it off.** Keep the built code; do not delete. Revisit a
subscription only when both are true: **1,000+ pairs active in a month** and **at least 5% of
pairs that saw the preview bought a book**. Then the subscription shape is "the book is always
being made": monthly chapters, each year's book included, a discount on print, at about
$24.99 a year for the pair, yearly-led, no trial. The parcel can fold into it or retire.

Build cost, roughly: recap card and preview, small; the book renderer (SwiftUI pages to PDF,
from content the app already syncs), medium; purchase and server record, small (reuse the pack
machinery); print partner, large and later.

## Numbers

Nothing here is measured: the admin API could not be read from this session, so active pairs
are an assumed ceiling of 1,000. Apple's Small Business rate (15%) is applied.

| Option | Assumption | Income a year at 1,000 active pairs |
| --- | --- | --- |
| Plus v2 | 1.5% of pairs, about $23 gross each (subscription.md) | about **$300** |
| Book of Us | 5% buy one $9.99 book per edition, two editions a year | about **$850** |
| Book, printed | 2% order one, about $15 margin each | about **$300** |
| Coin packs | 2% buy about $10 once (catalogue caps a pair at $27) | about **$170** |
| Tip jar | 1–2% tip about $4 | about **$50–$100** (no data anywhere) |

- None of these pays for the weeks they take. At 10,000 pairs multiply by ten: still a side
  income. What moves money is the number of pairs that form and stay.
- So the honest reason to sell now is **to learn whether pairs pay at all, and for what**, with
  the cheapest build that also improves retention. The free recap does that; the book rides on it.
- A subscription is worth its build only past roughly 10,000 active pairs, or if the book shows
  pairs pay at well above the benchmarks.

## Test before building

All within a month, no new purchase code.

1. **Turn on the coin packs** ([economy.md](economy.md#plan), already built). Answers "does any
   pair pay anything". Needs the owner's App Store Connect steps, which every option needs.
2. **A "would you want your book?" card** in the Us tab, as an experiment (`book-probe`, two
   variants that differ only in the price shown: `$7.99` and `$14.99`), for pairs together 30+
   days. Copy: "We're making a book of the two of you: your notes, drawings, photos and answers.
   Would you get one for **$9.99**?" Buttons: "Yes, tell me when it's ready" / "Not for me".
   It sells nothing and says so; no fake checkout. Events: `BookProbeShown`, `BookProbeAnswered`
   with the answer and variant. Describe it in the review notes (2.5.19).
3. **A web waitlist** for the printed book on ourio.app, reusing the quiz's mock-checkout step
   counts: price shown, "Notify me", email only with consent.

| Read after | Go | Stop |
| --- | --- | --- |
| 150+ pairs shown the card | 15%+ of pairs say yes at the price shown (stated intent runs 3 to 5 times real buying, so this means about 3–5% real) | under 5% yes at $7.99 |
| Packs on for 4 weeks | any steady pack sales: pairs pay | no sale at all: no paid product will sell yet; spend the time on growth |

The probe is cheap enough to start now and read before Valentine's Day 2027, the first date a
"first months" book would sell.

## Open questions for the owner

1. Is a book the thing you would buy for your own pair? If not, which option above is closer?
2. One purchase per book, or should the first edition be free to every pair as a gift, with
   later editions paid?
3. Is a free monthly recap acceptable as new free scope, independent of selling anything?
4. Printing: wait for the digital book's numbers, or line up a print partner now?

## Evidence

All read 2026-12-03 by research passes through WebSearch and WebFetch with a summarizer in
between; quotes are as extracted and should be checked on the page before public use.
UNVERIFIED marks third-party estimates or claims not confirmed at a primary source.

### Couples apps

- Paired: https://apps.apple.com/us/app/paired-couples-relationship/id1469609343 ;
  partner coverage https://support.paired.com/en/articles/164624-does-my-partner-have-to-pay-to-use-paired-premium-as-well ;
  reviews https://justuseapp.com/en/app/1469609343/paired-couples-relationship/reviews ;
  review themes https://unitq.com/unitq-scorecards/paired ;
  4x revenue https://www.revenuecat.com/blog/growth/three-of-the-ways-that-paired-4x-revenues.md ;
  funding https://techcrunch.com/2021/05/27/paired-pulls-in-3-6m-to-encourage-more-couples-to-get-cosy-with-app-based-relationship-care
- Between: https://apps.apple.com/us/app/between-the-app-couples-love/id458035189
- Couply: https://apps.apple.com/us/app/couply/id1484241314
- Cupla: https://apps.apple.com/us/app/cupla/id1557764033 ; https://toolguide.io/en/tool/cupla/
  (UNVERIFIED)
- TwoGether: https://apps.apple.com/us/app/-/id6748656803
- Lasting: https://apps.apple.com/us/app/lasting-marriage-couples/id1225049619 ;
  https://www.choosingtherapy.com/?p=14157
- Agapé: https://apps.apple.com/us/app/agape-feel-close-when-apart/id1507907556
- Love Nudge: https://apps.apple.com/us/app/love-nudge/id495326842
- Raft: https://apps.apple.com/us/app/raft-shared-calendar/id949819247
- Lovewick: https://apps.apple.com/us/app/id1516199115?l=en-us
- Flamme: https://apps.apple.com/us/app/flamme-cozy-couples-app/id1583601044
- Widgetable: https://apps.apple.com/us/app/widgetable-besties-couples/id1641107226 ; revenue
  estimates https://appgoblin.info/apps/1641107226/keywords (UNVERIFIED)
- Beloved / CoupleGrow reviews: https://justuseapp.com/en/app/6443615953/beloved-couples-relationship/reviews
- Honeydue tips: https://www.nerdwallet.com/finance/learn/honeydue-app-review
- Locket Gold: https://help.locket.com/en/articles/11057185-what-is-locket-gold-and-what-features-are-included ;
  half ads, half Gold, about $4/mo https://www.aol.com/articles/gen-alpha-loves-photo-dump-160101343.html
  (Business Insider, 2025-10-10); 100,000+ subscribers
  https://techcrunch.com/2025/11/03/lockets-social-app-is-picking-up-steam-with-gen-alpha
- Bondfire: no such app found (UNVERIFIED). Sweetie, Love8 and shared-journal apps: nothing
  usable found this pass; Love8's prices are in subscription.md.

### Analogues and keepsakes

- Duolingo 9.0% paid penetration, Q3 2025:
  https://www.sec.gov/Archives/edgar/data/1562088/000162828025049514/q3fy25duolingo9-30x25share.htm
- Finch: https://apps.apple.com/us/app/finch-self-care-pet/id1528595748 ;
  https://www.internetmatters.org/advice/apps-and-platforms/wellbeing/finch/ ; revenue estimate
  https://adapty.io/paywall-library/finch/ (UNVERIFIED)
- Forest: https://apps.apple.com/us/app/forest-focus-for-productivity/id866450515
- Day One plans: https://dayoneapp.com/guides/premium-subscription/day-one-pricing-features-guide/ ;
  books https://dayoneapp.com/guides/book-printing/
- Daylio (prices UNVERIFIED): https://daylio.net/faq/docs/daylio-faq/about/daylio-premium-features/
- Tiimo freemium: https://www.tiimoapp.com/blog/why-tiimo-went-freemium
- Strava 2020: https://www.engadget.com/strava-is-moving-some-free-features-behind-a-subscription-120156844.html
- Spotify Duo: https://www.macrumors.com/2026/01/15/spotify-increasing-subscription-prices/
- Chatbooks: https://chatbooks.com/yearbook
- FamilyAlbum: https://blog.family-album.com/blog/familyalbum-vs-tinybeans-which-is-better-after-the-price-hike/
- Tinybeans: https://tinybeans.com/faqs/photobooks/
- Halide pay-once share: https://lux.camera/lux-year-4-doubling-down/
- Lifetime pricing: https://www.revenuecat.com/blog/growth/lifetime-subscriptions
- Overcast patronage: https://marco.org/2016/09/ ; Apollo tips: https://techcrunch.com/?p=2551202

### Benchmarks

- RevenueCat State of Subscription Apps 2026: https://www.revenuecat.com/state-of-subscription-apps-2026/
- RevenueCat 2025: https://www.revenuecat.com/state-of-subscription-apps-2025
- Adapty 2025: https://adapty.io/reports/state-of-in-app-subscriptions-2025/

### Apple and law

- App Review Guidelines 3.1.1 (tips, gifting, IAP for unlocks), 3.1.1(a) (US link-outs),
  3.1.2(a) (ongoing value), 3.1.3(e) (physical goods outside IAP):
  https://developer.apple.com/app-store/review/guidelines/
- Family Sharing cannot be turned off once on: https://developer.apple.com/news/?id=ksfkdwpr
- Epic v. Apple commission:
  https://9to5mac.com/2025/12/11/apple-defeats-ban-on-charging-commission-on-linked-out-purchases-from-ios-apps/ ;
  https://www.macrumors.com/2026/04/29/epic-games-wins-reversal-app-store-fee-battle/
  (current commission UNVERIFIED)
- GDPR Art. 20, data portability: a pair's own data must be exportable without charge.

### Repo read

docs/subscription.md, economy.md, payments.md, web-flows.md, who-knows-who.md, experiments.md,
analytics.md, love-streak.md, gameplay-vision.md, admin.md, architecture.md, README.md, and the
target list in `packages/ios/features/Sources`.
