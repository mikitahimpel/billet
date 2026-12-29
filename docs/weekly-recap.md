# Weekly recap

**Status:** design, built behind the `weekly-recap` flag (off, draft). It is Plus release 2 of
[plus-pair.md](plus-pair.md#the-cheapest-first-release): one card a week for the pair, what you
did together, with a few plain insights. It needs no art and no new storage.

## In one paragraph

Every Monday the Us tab gets a card, **Your week**, about the seven days that just ended: how many
notes and drawings the two of you sent, games you played, times you looked after the cat, new
pieces for the room, the days you were both here and a couple quiz you both answered. Those counts
are free, for both partners. A pair with Plus also gets up to three plain lines about the week
("Thursday evening was your busiest."). The server works the card out when the phone asks, from
what the pair's room already keeps for its Inbox; nothing new is stored and nothing is pushed.

## Kind rules

Each is testable, and the server's and the app's tests hold them.

- **Together, never side by side.** Every number is the pair's total. No count, line or chart says
  which partner did what, so nothing on the card can read as "you did less than her".
- **No score.** No points, grade, rank, percentage or comparison with other pairs.
- **Only upward against the pair's own past.** A line compares with earlier weeks only to say
  something is a best ("Your most notes in three weeks."), and is left out otherwise. Never
  "fewer than last week".
- **Nothing that counts what didn't happen.** A row whose count is 0 is left out. "Days you were
  both here: 5" never adds "of 7". A quiet week (under three things done together) has no card at
  all.
- **No streak loss.** The card never names the streak, a missed day or a restore.
- **No guilt, no should.** No "only", "just", "still", "try to" or "don't forget".
- **No push and no badge.** The card is the only surface. It opens nothing by itself.
- **Plus is a tap away, never in the way.** A free pair sees one quiet row under the counts; the Plus
  sheet opens only when it is tapped ([subscription.md](subscription.md#where-it-stands)).

## The week

A week runs from Monday 00:00 to the next Monday 00:00 in the couple's time zone: the offset the
room keeps for the cat (the app sends it with every care event), or UTC before there is a cat. The
card shows the last complete week, from Monday until Sunday night, then gives way to the next. A
pair formed mid-week gets a card for the days it was paired, with smaller counts and nothing that
says so.

## What the card counts

All from the pair's room (`PairRoom`, its SQLite), which the Inbox already reads. The Inbox keeps
30 days (`activityRetentionDays`), so a week, and the two before it, are always there.

| Row | Counted from | Free | Shown when |
| --- | --- | --- | --- |
| Drawings | `NoteSent` with kind `Drawing` | yes | > 0 |
| Photos | `NoteSent` with kind `Photo` | yes | > 0 |
| Notes in words | `NoteSent` with kind `Text` | yes | > 0 |
| Games played | `CatGamePlayed` (the cat's games and Draw & guess), `MouseFound` (Mischief), a Who knows who round both answered (`guess_answers`), a turn game with a move in the week (`pair_game_moves`) | yes | > 0 |
| Cat care | `CatFed`, `CatPetted`, `CatPlayed` | yes | > 0 |
| New pieces for the room | the pieces in each `Purchased` | yes | > 0 |
| Days you were both here | local days on which each partner did at least one of the above, or reacted, shared a mood or watered a plant | yes | > 0 |
| Couple quiz | packs both partners have answered, the later answer in the week (`quiz_answers`, D1) | yes | > 0 |

**Not counted, and why.** *Pick tonight matches:* swipes are kept 24 hours by the privacy policy,
so last week's matches are gone; counting them needs a kept number per week, the owner's call
([Open questions](#open-questions)). *Pieces placed:* a placement keeps no time, so the card counts
new pieces instead. *Turn games* (Sudoku for two, A way up, Two keys, Checkers): the room keeps
only each game's current round, so a game counts once in a week however many rounds it had.

## What Plus adds: what we noticed

Up to three lines, chosen by the server in this order, each only when it is true and clear. The
server works them out only for a pair with Plus; the phone cannot ask for them otherwise, as with
the quiz's reading (`RecapAccessLive`, like `QuizAccessLive`).

| Insight | True when | Line |
| --- | --- | --- |
| Busiest evening | one weekday's evening (17:00 to midnight) had at least 3 things done, and more than any other evening | "Thursday evening was your busiest." |
| The game you played most | one game had at least 2 rounds, and more than any other | "The game you played most: Draw & guess, 6 rounds." |
| A best | this week's notes are at least 5 and more than in each of the two weeks before | "Your most notes in three weeks." |
| How you wrote | at least 4 notes, and more than half of one kind | "Most of your notes were drawings." (photos / written words) |

A pair with Plus whose week holds none of these sees no section, and no line that says there is
nothing.

## Copy

Final English. `[Cat]` is the cat's name.

**Card** (Us tab, above the couple quiz's card, a `ModuleCard` with a clay calendar mark):

| Part | Copy |
| --- | --- |
| Title | Your week |
| Line | the first two counts that are not 0, in this order: notes (drawings, photos and words together), games, cat care, days. "12 notes and 9 games." · "14 times with [Cat] and 5 days together." · one count alone: "5 days together." |
| Button | Open |
| Failed | "Couldn't load your week." · Try again |

**Sheet** (`BilletSheet`, `.medium`, informational: `xmark` only):

| Part | Copy |
| --- | --- |
| Title | Your week |
| Subtitle | 21–27 December (one month: "21–27 December"; across two: "29 December – 4 January") |
| Rows (`GroupedSection`, `Row` with a quiet `RowIcon`) | Drawings · Photos · Notes in words · Games played · Time with [Cat] · New pieces for the room · Days you were both here · Couple quiz answered together; each with its count as the detail |
| Footer | Counted for the two of you together. |
| Plus section header | What we noticed |
| A line | the line from the table above, one `Row` each with a quiet mark |
| Free pair, instead | "A few plain things about your week, with Ourio Plus." and the quiet button "See Ourio Plus", which opens the Plus sheet (`PaywallShown` with `recap`) |
| Load failed | `ErrorState`: "Couldn't load your week." with `RetryButton` |

## When it appears

- On the Us tab, from the first Monday the server answers with a week, until the next week takes
  its place. Never on Home, in a push, in a widget or in onboarding.
- Before the server answers, the card draws what it showed last (`CardMemory`), or nothing on a
  phone that has never had one, so it never pushes the cards below it down
  ([design-system.md](design-system.md#rules), rule 20).
- A quiet week, an unpaired phone, or the flag off: no card.

## Server

**Computed on read**, not by a scheduled job. The room already keeps every row a week needs; a
week's tally is one scan of a few hundred rows in the pair's own Durable Object; a pair that never
opens the Us tab costs nothing; and there is no new table to keep, migrate or delete when the pair
ends. A job over every pair would write a stored copy of the same numbers, which the privacy
policy would then have to cover.

| Piece | Where |
| --- | --- |
| `GET /v1/recap` | `packages/backend/recap`: 404 while `weekly-recap` is off for the pair (the dev stage ignores it, as it does `pair-report`), for an unpaired caller, or before the room opens |
| `RecapAccess` / `RecapAccessLive` | the flag, the pair, Plus (the Plus gate, then the subscription: `active` / `offered` / `closed`), the room's tally and the quiz's answers |
| `PairRoom.recapTally(at)` | the last complete week's counts, the evenings, the games and the two weeks before, from `activity`, `guess_answers` and `pair_game_moves` |
| `WeeklyRecapResponse` | `packages/contracts/http-api/src/recap.ts`, new: `Ready` (week, counts, insights) or `Quiet` (week) |

Insights are `Closed` (the Plus gate is closed: a declared minor, `plus` off), `Offered` (no Plus:
the app shows the quiet row) or `Active` with the lines as data (`BusiestEvening` with a weekday,
`TopGame` with the game's id and rounds, `MostNotes`, `NoteKind`); the app writes the copy and
drops a line it does not know. No response app 1.0 decodes changes: the route is new.

## Events

| Event | Detail | When |
| --- | --- | --- |
| `RecapShown` | none | once per week per phone, the first time the card draws that week's counts |
| `RecapOpened` | none | each time the sheet opens |

Pair-level only: the server adds the pair, as for every event; the detail never carries a count.
`PaywallShown` with `recap` (already allowed) counts the Plus sheet opened from the card.

## Privacy

Nothing new is stored on the server: the card is worked out from the Inbox rows, Who knows who
answers, turn game moves and quiz answers already kept, each with its own retention, and dropped
once answered. The phone keeps the last week's card to draw it at once. [privacy.md](privacy.md)
says so, and lists the two events.

## Build

| PR | What |
| --- | --- |
| 1 | this design |
| 2 | backend: flag, contracts, the room's tally, `/v1/recap`, `RecapShown` and `RecapOpened`, analytics.md and privacy.md |
| 3 | iOS: wire types, `RecapClient`, `FeatureRecap` (card, sheet, machine), the Us tab, events, before/after shots |

## Open questions

1. **Pick tonight matches.** Keep a count of matches per week in the room (a number, no title) so
   the card can say "3 films you both wanted"? It changes the privacy policy by one line.
2. **Dismiss.** The card has no close; it gives way to the next week. Add "Hide this week" in its
   sheet's menu?
3. **More weeks.** A Plus pair could scroll back through earlier weeks (four at most, within the
   Inbox's 30 days).
