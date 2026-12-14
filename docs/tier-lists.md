# Tier lists for two

**Status:** approved by the owner 2026-12-04, with the rules below from the manager the same day;
being built in the order of the [build plan](#build-plan). It is the reference module of
[modules.md](modules.md): its own contracts, context, tables, routes, flag, events, push kind and
deletion, plugged in through one registration point per layer.

**The short version.** Pick a theme ("Dinners"). Each of you puts its twelve cards into the rows S,
A, B, C and D on your own. Before the lists open, each may guess where the other put three cards.
When both are done the two lists open side by side, with the matches and the biggest gaps marked
and how the guesses went. Later the pair can make one list together. By turns, across two cities,
two or three minutes each.

## Rules

- **One free game per pair.** A pair without Plus plays one whole game for free: a ready theme from
  the starter pack, both rankings, the guesses and side by side. Starting any later game needs
  Plus; one subscription covers both, so either partner's Plus starts it, and a game started under
  Plus is played to the end by both even if Plus ends meanwhile.
- **Where Plus can't be bought, nothing is locked behind it.** While Plus is `closed` to the caller
  (the `plus` flag off, as in the first release, or an account that answered 13 to 17), the one-free-
  game limit does not apply: `newGame` stays `free` after every game, so new games on the starter
  themes stay open. The app then shows only what can start: no Plus pack, chip or line, no "Your free
  game", no own themes, no "Make your own" and no "Make one together". Once Plus is offered, the pair
  is `locked` again if it has had a free game.
- **Nothing made is ever locked.** Every finished game stays on the pair's list for both of them,
  the free one included, with both lists and the guesses. The partner's list is never behind Plus.
- **Plus adds:** new games, every theme pack after the starter, own themes and cards, photos on
  cards, and one list made together.
- **Own themes never start blank.** "Make it yours" starts from a ready theme; "From the card
  library" starts from a name and ticked cards. Own cards on top are optional.
- **Pictures.** Release 1 is words plus one system emoji per card. The card's picture model also
  carries our own artwork later and the pair's photos (Plus), each with a source and an attribution
  line, so a licensed image can show its credit. No posters, logos or third-party images in our
  themes. A film theme with TMDB posters would be a module of its own behind its own flag, off, and
  is not built: charging for an app that integrates TMDB is commercial use under TMDB's API terms
  (2.A) and needs an agreement the owner does not have.
- **Words.** Every theme keeps the topic bans of [web-flows.md](web-flows.md#what-the-quiz-is-in-words):
  no sex, health, religion, politics, sexual orientation, money owed or violence; no personality
  types, no percentage that looks like a measurement, no fortune-telling. A result names cards and
  rows, never a person. The server refuses an own theme or card that is empty or over length; it
  does not read the words.
- **The cat is scenery.** It may sit on the poster; it never ranks, judges or reacts.
- **No nag.** One push per turn, no reminder, no streak, no tally between the two across games.

## The flow

```text
Us tab → Tier lists card
  ├─ no game yet ─► Pick a theme ─► Rank ─► Guess (optional) ─► Waiting
  ├─ partner started ─► Rank ─► Guess ─► Side by side (if the partner is done) or Waiting
  ├─ both done ─► Side by side ─► (Plus) Make one together
  └─ Past games ─► any finished game, side by side
New game ─► (no Plus, free game used) ─► Plus sheet, placement `games`
```

A pair has at most one open game. The one who started it can drop it while the partner has not
finished ("Drop this game"); a dropped free game gives the free game back. Rankings change freely
until both are in; then the game opens and both lists lock.

### Both phones

| Moment | Leo (started) | Mia |
| --- | --- | --- |
| Leo starts "Dinners" | ranks at once | one push: "Your partner started a tier list: Dinners. Your turn, whenever you like." The card: "[Leo] started Dinners. Your turn." |
| Leo finishes first | "Your list is in. When [Mia] finishes, you'll see both side by side." | no second push |
| Mia finishes | push: "Both lists are in: Dinners. See them side by side." | side by side opens at once |
| Not paired | the card: "Rank things together. Invite your partner to play." with the invite | — |

## Screens and copy

Copy is final English; `[Mia]` is the partner's name on this phone, else "your partner". Built from
the design system: `Screen`, `PrimaryButton`, `SecondaryButton`, `Card`, `GroupedSection`, `Chip`,
`PosterCard`; the five rows use the existing tints (`UsTint`) in a fixed order, never new colours.

### The card (Us tab, Games)

| State | Title | Line | Button |
| --- | --- | --- | --- |
| No game, free game left | Tier lists | Rank twelve things on your own, then see both lists side by side. | Start |
| No game, free game used, no Plus | Tier lists | Your free game is kept here. New games come with Ourio Plus. | Open (the sheet: past games and "See Ourio Plus") |
| No game, Plus closed | Tier lists | Rank twelve things on your own, then see both lists side by side. | Start (starter themes only, no Plus words) |
| No game, Plus | Tier lists | Pick a theme and rank it, each on your own. | New game |
| [Mia] started, I haven't ranked | Tier lists | [Mia] started [Dinners]. Your turn. | Rank |
| I started, I haven't ranked | Tier lists | You started [Dinners]. Your turn to rank. | Rank |
| Mine done | Tier lists | Waiting for [Mia]'s list. | See my list |
| Both done (no game going on, Plus) | Tier lists | [Dinners]: same row for 5 of 12. | Open |
| Not paired | Tier lists | Rank things together. Invite your partner to play. | Invite |

### Pick a theme

- Title **"Pick a theme"**. Free game: only the starter pack, under the header "Your free game", line
  "One whole game is free for the two of you." With Plus: every pack, then "Your themes".
- A theme row: its emoji, title, "12 cards". A Plus pack without Plus shows a `Chip` "Plus" and opens
  the Plus sheet.
- Buttons at the bottom with Plus: "Make your own" (sheet: "Start from a theme" · "From the card
  library").

### Rank

```
┌──────────────────────────────────────┐
│ ✕  Dinners                    2 of 12│
│ ┌──┬───────────────────────────────┐ │
│ │S │ 🍕 Pizza   🍜 Ramen           │ │
│ ├──┼───────────────────────────────┤ │
│ │A │ 🌮 Tacos                      │ │
│ ├──┼───────────────────────────────┤ │
│ │B │                               │ │
│ ├──┼───────────────────────────────┤ │
│ │C │                               │ │
│ ├──┼───────────────────────────────┤ │
│ │D │                               │ │
│ └──┴───────────────────────────────┘ │
│  Still to place                      │
│  [🥗 Salad] [🍣 Sushi] [🍝 Pasta] …  │
│ [            Done            ]       │
└──────────────────────────────────────┘
```

- Title: the theme; trailing "3 of 12" placed. Under the rows, "Still to place" and the cards left,
  wrapping. "Done" stays disabled until every card has a row, with the line "Place every card to
  finish."
- **Drag:** long-press a card (0.25 s), drag it onto a row; the row under the finger lifts. Dropped
  outside a row, the card goes back. A placed card can be dragged to another row or back to "Still
  to place".
- **Tap, then tap:** tap a card to pick it (it lifts, the rows show "Put here"), tap a row to place
  it; tap the card again to put it down. This works without dragging at all.
- **VoiceOver:** each card is one element, "Pizza, in row A" or "Ramen, not placed", with the
  actions "Move to S" … "Move to D" and "Not placed". Each row reads "Row S, 2 cards: Pizza, Ramen".
- **Small phone (SE):** rows are as tall as one line of chips, scrolling with the page; the cards
  left stay pinned above "Done". Large text: chips wrap and rows grow; nothing truncates a card's
  word.
- Rows are S, A, B, C, D, written as letters, never as "best" or "worst".

### Guess (optional)

- Title **"Guess [Mia]'s list"**. Line "Where did [Mia] put these three?" Three cards, the same for
  both of you in this game, each with the five rows as five chips across. "Done" is pinned at the
  sheet's bottom, with the quieter "Skip guessing" above it.

### Waiting

- **"Your list is in"** "When [Mia] finishes, you'll see both side by side." Under it, one line
  each: "You've ranked yours", "[Mia] is still ranking". "Done" pinned at the bottom; the quieter
  "Change my list" above it (until [Mia] finishes).
- The board keeps this phone's placed cards for the game, so quitting before "Done" loses none.

### Side by side

```
┌──────────────────────────────────────┐
│  Dinners                             │
│  Same row for 5 of 12                │
│        You          Mia              │
│  S   🍕 🍜         🍜                │
│  A   🌮            🍕 🌮 🍣          │
│  …                                   │
│ ┌──────────────────────────────────┐ │
│ │ Same row          🍜 Ramen  S    │ │
│ │ Furthest apart    🥗 Salad  A / D│ │
│ │ Your guesses      2 of 3 right   │ │
│ │ [Mia]'s guesses   1 of 3 right   │ │
│ └──────────────────────────────────┘ │
│ [   Make one together  (Plus)   ]    │
└──────────────────────────────────────┘
```

- Header: the theme, then "Same row for 5 of 12". Two columns, "You" and "[Mia]", each the five
  rows with their cards. A card in the same row on both sides wears a small ring.
- "Same row": the matched cards. "Furthest apart": up to three cards whose rows differ by two or
  more, as "A / D". None: "Nothing more than one row apart."
- Guesses: "Your guesses: 2 of 3 right" and "[Mia]'s guesses: 1 of 3 right"; tap opens the three:
  "Salad: you said B, [Mia] put it in D." A side that skipped: "No guesses this time."
- The columns are headed "You" and "[Mia]"; under them a legend: a honey "Same row" chip, "in both
  lists".
- "Make one together" in the page (Plus; where Plus is sold but not bought it opens the Plus sheet
  with the line "Making one list together comes with Ourio Plus."; where Plus is closed, nothing).
  Pinned at the bottom: "Done", and above it the quieter "New game" (or "See Ourio Plus" when the
  free game is used and Plus is sold).

### Make one together (Plus)

- Title **"One list for both"**, line "Start from where you agree. Either of you can move a card."
  The board starts with each card in the row between both of yours (rounded towards the higher
  row). Same board and gestures as Rank; "Save" keeps it for both, and the other phone sees it on
  next open. Under it "Last moved by [Mia]". When both save from the same version, the second
  "Save" is refused and the sheet reads the list again (`version` in `POST /v1/tiers/together`).

### Make your own (Plus)

- **Start from a theme:** pick a ready theme; title "Make it yours"; the list of its cards, each with
  "Remove", a field to rename and an emoji picker (system emoji); "Add a card" at the end; a name
  field at the top filled with the theme's name. "Save" needs a name and 4 to 20 cards.
- **From the card library:** name field ("Name your theme", placeholder "Weekend breakfasts"),
  then categories (Food, Going out, At home, Trips, Little things, Seasons), each a grid of cards to
  tick; "Suggested" first: the cards of the categories nearest the name's words. Counter "7 picked".
  "Add your own card" at the end. Same limits.
- Photos on a card: in either editor, a card's "Add a photo" (the photo library); the phone sends
  it as a JPEG at most 800 points on its long side. The photo replaces the emoji and is the pair's,
  kept with the pair's other photos.
- **Own themes** sit under the packs in "Pick a theme". A tap starts a game; "Change theme" (a
  pill under the list, also the row's context menu and VoiceOver action) opens the same editor,
  with "Delete theme".
- Errors: "Give your theme a name." "Pick at least 4 cards." "Up to 20 cards." "Up to 24 letters."

### Past games

In the sheet, under the game going on and "New game": "Past games", newest first, each "Dinners · 12 March · same row for 5 of 12",
opening side by side. All of them, free and Plus, stay for both.

## Themes

Release 1 ships the **starter pack** (the free game picks from it) and one **more** pack (Plus). Each
theme has 12 cards; every card is a word and one system emoji, our words only.

| Pack | Theme | Cards |
| --- | --- | --- |
| starter | Dinners | Pizza, Ramen, Tacos, Sushi, Curry, Burgers, Pasta, Salad, Dumplings, Soup, Stir-fry, Breakfast for dinner |
| starter | Date ideas | Picnic, Cinema, Long walk, Cooking together, Museum, Board games, Concert, Stargazing, Bike ride, Café, Bowling, Night in |
| starter | Holiday places | Beach, Mountains, Big city, Countryside, Lake, Island, Road trip, Camping, Old town, Desert, Snow, Spa hotel |
| starter | Chores | Dishes, Laundry, Hoovering, Cooking, Shopping, Bins, Ironing, Bathroom, Plants, Making the bed, Tidying, Recycling |
| more | Evening kinds | Film night, Game night, Takeaway, Friends over, Early night, Bath, Reading, Walk, Cooking, Music, Puzzle, Doing nothing |
| more | Gifts | Flowers, Book, Handwritten note, Trip, Concert tickets, Something homemade, Jewellery, Plant, Photo album, Chocolate, Experience day, Socks |
| more | Breakfasts | Pancakes, Croissant, Porridge, Eggs, Toast, Fruit, Yogurt, Cereal, Bagel, Full breakfast, Smoothie, Skip it |
| more | Seasons and weather | Spring, Summer, Autumn, Winter, Rain, Snow, Thunder, Fog, Heatwave, First frost, Windy, Sunny cold day |
| more | Snacks for a film | Popcorn, Crisps, Chocolate, Nachos, Ice cream, Sweets, Nuts, Fruit, Cheese, Pizza, Biscuits, Nothing |

The card library (release 2) holds every card above plus more per category, with an emoji each; it
ships with the code, like the themes. A theme's version goes up when its cards change; a game keeps
the cards it started with.

## Data and routes

No response that app 1.0 decodes changes: every route is new and 1.0 never calls one.

**Contracts** (`packages/contracts/tiers`, `@billet/contracts-tiers`, depends on `effect` only):

- `TierRow`: `s`, `a`, `b`, `c`, `d`. `CardId`: kebab-case, up to 40. `CardWord`: 1 to 24 characters.
- `CardPicture`: `{ kind: "emoji", emoji }` (release 1), `{ kind: "art", id, source, attribution }`
  (our artwork, later), `{ kind: "photo", media }` (Plus). An app that does not know a kind shows
  the word alone.
- `TierCard`: `{ id, word, picture? }`. `TierTheme`: `{ slug, version, pack, title, emoji, cards }`.
  `ThemePack`: `{ id, title, access: "starter" | "plus" }`.
- `Ranking`: card id to row, every card once. `Guesses`: up to three `{ card, row }`.
- `TierGame`: id, the theme as it was at the start (title, emoji, cards), who started, state
  `ranking` / `open` / `dropped`, my ranking, my guesses, the partner's progress (`none`, `ranked`),
  and, once open: both rankings, `sameRow` (card ids), `furthest` (up to three), both guess results,
  and `together` (the shared list) when made.
- `TiersHome` (`GET /v1/tiers`): the packs and themes with their access, the pair's own themes,
  the open game, past games (summaries), `paired`, `plus` (`active` / `offered` / `closed`, as the
  quiz), `newGame` (`free`, `plus`, `locked`, `unpaired`, `busy`). Fields added later (`own`,
  `together`) are optional, so a build reads an older server's answer.
- `tiers-rules.ts`, pure: the three guess cards picked from the game id, the "same row" cards,
  "furthest apart", the guess results and the middle row for "make one together". The server
  computes them; the Swift mirror in `TiersInterface` is tested against the same fixture table.

**Storage** (D1, the module's own tables, `packages/backend/tiers`):

| Table | What | Kept |
| --- | --- | --- |
| `tier_games` | id, pair, theme snapshot (JSON, its `ref` the slug or own theme id), started by, started at, opened at, free, guess cards, together (JSON), together version, together by, together at | until the pair ends |
| `tier_lists` | game, user, ranking (JSON), guesses (JSON), ranked at | with the game; the user's rows go with their account |
| `tier_themes` | id (`own-` and a UUID), pair, title, emoji, cards (JSON), made by, made at, version | until the pair ends |

A game lives with its pair: rankings mean nothing without the other list. The free game is counted
as "this pair has a game with `free` set that was not dropped". Photos are kept as the pair's media
(`MediaStore`), so they go with the pair like every other photo: the app uploads one with the
existing `POST /v1/media` and puts its key on the card as an `image` with source `pair`; saving the
theme refuses a key outside the pair's media.

**Routes** (signed in; 404 while closed):

| Route | Does |
| --- | --- |
| `GET /v1/tiers` | `TiersHome` |
| `POST /v1/tiers/games` | `{ theme }` (a slug or an own theme id): starts a game; 409 when one is open, 403 without Plus once the free game is used (never while Plus is `closed`), for a Plus theme or for an own theme |
| `GET /v1/tiers/games/<id>` | `TierGame` |
| `POST /v1/tiers/lists` | `{ game, ranking, guesses }`: my list; 409 once open |
| `POST /v1/tiers/drop` | `{ game }`: the starter drops a game not yet open |
| `POST /v1/tiers/together` | `{ game, ranking, version }`: the shared list, Plus, once open; 409 before that or on an older version; answers `TierGame` with `together` |
| `GET /v1/tiers/library` | the card library (`TierLibrary`): six shelves with their cards and the words "Suggested" matches |
| `POST /v1/tiers/themes` | `{ id, title, emoji, cards, from }`: a new own theme (`id` null) or a change to one, Plus; 4 to 20 cards with distinct ids, a photo only from the pair's media; answers `TiersHome` |
| `POST /v1/tiers/themes/delete` | `{ theme }`: either partner deletes an own theme, without Plus; games keep their copy; answers `TiersHome` |

Errors are `ApiError` cases app 1.0 already decodes: 404 `NotFound`, 400/403/409 `InvalidRequest`,
503 `Unavailable`.

**Push.** Kind `tiers`, thread `tier-lists`, title "Tier lists", sent once per turn through the
platform's `PartnerPush` (one try; the card shows the state anyway), only to the partner's devices.

| When | To | Body |
| --- | --- | --- |
| a game starts | the partner | Your partner started a tier list: [Dinners]. Your turn, whenever you like. |
| both lists are in | the one who finished first | Both lists are in: [Dinners]. See them side by side. |

**Deletion.** The pair ends: every game, list and own theme of the pair, and its media. The account
is deleted: its `tier_lists` rows; the pair has ended first.

## Flag

| Key | Kind | Default | Gates |
| --- | --- | --- | --- |
| `tier-lists` | flag | off | every `/v1/tiers*` route; the app shows the card only while `GET /v1/tiers` answers 200. The dev stage ignores it, as it ignores `pair-report` and `plus`, so dev and the Labs TestFlight build have tier lists with no admin step. For a caller with no pair it counts only when on for everyone |

Plus is checked on the server (`PlusGate` and the pair's subscription), never on the phone.

## Events

| Event | Detail | The question it answers |
| --- | --- | --- |
| `TiersOpened` | none | Is the card found? |
| `TiersGameStarted` | the theme's slug, or `own` | Which themes start games? |
| `TiersRanked` | the theme's slug, or `own` | How many finish their list? Sent once the server kept it |
| `TiersGuessed` | none | Do people guess, or skip? |
| `TiersOpenedSideBySide` | none | How many games are seen side by side? |
| `TiersTogetherMade` | none | Is "make one together" used? (Plus) |
| `TiersThemeMade` | `template` or `library` | How do people make their own themes? (Plus) |
| `PaywallShown` | placement `games` | existing event, the placement every feature module shares |

Admin area "Tier lists" with these labels. Never a card's word, a row or a guess.

## Build plan

| # | PR | Machine |
| --- | --- | --- |
| 0 | this doc and [modules.md](modules.md) | host |
| 1 | the module registry on each layer ([modules.md](modules.md#migration-plan) PRs 1 and 2) | host + Mac |
| 2 | release 1, contracts and server: `contracts-tiers`, `backend-tiers`, tables, routes, flag, push, deletion, events, privacy.md, analytics.md | host |
| 3 | release 1, iOS: `TiersInterface` (machine, board, rules, copy; Foundation only, tested on the pc) and `FeatureTiers` (card, theme picker, board with drag, tap and VoiceOver, guess, waiting, side by side, past games) | Mac |
| 4 | release 2: own themes from a template and the card library, Plus gating of new games and packs, photos on cards, make one together | host + Mac |

## Open questions

| Question | Recommendation |
| --- | --- |
| A pair that unpairs and pairs again gets a new free game (the pair is new). Keep? | Yes: the old pair's games are gone with it. |
| Should "Past games" be Plus? | No: what was made stays (plus-pair.md "Never limited"). |
| A licensed image library (Unsplash, Pexels) for card pictures? | Later, as `art` pictures with source and attribution; not before our own art. |
