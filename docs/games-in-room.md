# Games in the room

The pair's games live at a piece in the Living room: the chest, "Play together". In Release it is
behind the server flag `play-place` ([Flag](#flag)); in Debug and Labs TestFlight builds the Labs
switch Settings > Labs > Games > **Games in the room** (`labs.gamesInRoom`) turns it on or off on one
phone whatever the server says. With neither, nothing changes.

- **The place** is the Living room's low chest by the left wall (`base-nightstand`, "Nightstand" in
  Decorate, the one with the candle). No cat spot, visit or hide climbs it. Nothing is added to the room.
- **A tap** on it opens "Play together": what is going on first, then the games to start. Each game
  opens through its own way in: Sudoku for two, A way up and Draw & guess as their Us screens, Hide &
  seek as its sheet, the mystery as its case file. A game is listed only when its own flag allows it
  (`PuzzlesGate`, `mischiefOn`, the mystery's book).
- **The Us tab's shelf** keeps its games. A game's Plus access is the same wherever it is opened (the
  chest, the Us tab, the cat's sheet): the app reads one gate (`PlayGate`), so a new game past the free
  one meets the locked page from any of them.
- **The news** is the chest itself: a warm point light low on its side facing the room, up for the first
  look at something new (`PlayPlaceMachine.firstLook`), then low until the sheet is opened, which marks
  everything it shows as seen. Reduce Motion holds it at one level. No text, badge or tag over the room.
  The perf tiers that keep only the widest light leave this one on (`PlayGlow.name`).
- **VoiceOver** finds the chest as a button, "Play together", whose value says what waits.
- **Decorate**: the light and the tap follow the piece wherever it stands; while it is stored there is no
  place. The Bedroom has none.
- The sheet explains itself once, the first time it opens (`play.memory`).

## Ourio Plus

Decided by the owner 2026-12-29. The games the chest holds that were never released are part of
Ourio Plus, with the first game of each free. The rule is tier lists' ([tier-lists.md](tier-lists.md#rules)),
per game:

- **One whole game of each for free.** A pair without Plus plays one game of each Plus game, start to
  end, for free. Starting a later one needs Plus. One subscription covers both: either partner's Plus
  starts it.
- **A game started is played to the end** by both, even if Plus ends meanwhile. Only a start is
  checked, never a move, a find or a guess.
- **Where Plus can't be bought, nothing is locked.** While Plus is `closed` to the caller (the `plus`
  flag off, or an account that answered 13 to 17), every game is open and no Plus word shows, exactly
  as tier lists do. Once Plus is offered, a game whose free one is used is `locked`.
- **Shipped games stay free and are not touched:** the care games, Who knows who, Draw & guess (also
  listed in the chest), Pick tonight, and tier lists with their own rule. The kitchen, also in the
  chest, is not in the owner's list and stays free until the owner says otherwise.

| Game | Key | One game is | Free | Started by |
| --- | --- | --- | --- | --- |
| Sudoku for two | `sudoku` | a round (one board) | the first round | a `start` move of a new round on `/v1/pair-games` |
| A way up | `shelf` | a round (one shelf) | the first round | the same |
| Checkers | `checkers` | a round (one match) | the first match | the same |
| Two keys | `keys` | a round (one lock) | the first lock | the same |
| Hide & seek | `mischief` | a hide and its find | the first hide | a `MouseHidden` entry on `/v1/cat/events` |
| The mystery | `story` | a case (an episode) | the first case, in full | the first mark of a case neither partner has marked, on `/v1/story/marks` |
| Dots and boxes, Meet in the middle | (their own) | a round | the first round | as the pair games, when they are built |

### Access

Each Plus game has one access for the pair, from the caller's side:

| Access | When | The sheet's row |
| --- | --- | --- |
| `free` | Plus is `closed` to the caller | as today: title, line, chevron. No Plus word anywhere |
| `freeGameLeft` | Plus is offered, the pair has no Plus, the free game of this one is not used | the line, and under it "Your first game is free" |
| `plus` | the pair has Plus (trial, active, ending or grace) | as today; no badge |
| `locked` | Plus is offered, the pair has no Plus, the free game is used | the line, and a `Chip` "Plus" at the trailing edge instead of the chevron |

A game going on is always in "Going on" and always opens, whatever its access: `locked` stops only a
new one. A `locked` Hide & seek or mystery with nothing under way opens its locked page, not the game.
A pair game (Sudoku for two, A way up, Two keys, Checkers) always opens its screen, which shows the
round under way or the last one; its own start ("Start", "Another board", "New game") opens the
locked page.

### The locked page

A `BilletSheet` from the design system, with the game's own symbol on its tint, as every row has. No
blur, no hidden or greyed board, no countdown, no "only today", no line about the partner waiting.

| | Copy |
| --- | --- |
| Title | [Checkers] |
| Line | You've played your free game of [Checkers]. With Ourio Plus you both play as many as you like, of every game here. |
| The mystery | You've solved your free case. With Ourio Plus you both open every case after it. |
| What Plus adds (a short list) | "Every game in Play together, as often as you like" · "New cases of the mystery" · "The reading of your couple quiz" · "A parcel every month" (the Plus sheet's own list, as shipped) |
| Main button | See Ourio Plus |
| Secondary | Not now |

"See Ourio Plus" opens the Plus sheet with the place `games-chest` (`PaywallShown`), its benefits led
by "Every game in Play together". Inside a game, the button that starts the next round opens the same
page when the game is `locked`, and so does a new hide; the server refuses the start anyway
([Server](#server)). A new case of the mystery is stopped at the chest; from inside the case file the
server's refusal leaves the mark unsent.

### The partner

Plus is the pair's, so both phones see the same access after their next load. The partner of the one
who played the free game sees it "Going on" and then `locked`, as the player does. Nothing tells a
partner that the other met a lock or opened the Plus sheet: no push, no news, no line. When one buys
Plus, the other's games open on their next load, with the Plus sheet's existing "[Leo] set up Plus
for the two of you." where it already shows.

### The glow never sells

The chest lights only for a partner's move ([Which games tell](#which-games-tell-a-partners-move)).
A lock, a free game left, a game that came with Plus or Plus ending never light it, never put a
badge on the room and never send a push. The Plus sheet opens only on a tap.

### Server

The server decides, never the phone. Access comes from the pair room and the Plus gate, checked
like `QuizAccessLive` (the flag, the pair, Plus), and is answered by a new route:

| Route | Does |
| --- | --- |
| `GET /v1/play` | `PlayResponse`: `plus` (`active` / `offered` / `closed`, as the quiz) and `games`: each Plus game with its `access`. 404 while the place is off for the caller or there is no pair |

The room keeps, per Plus game, which game was the free one (`play_free`: game, ref, at; ref is the
round id, the episode or the hide's entry id). A start reaches the room with a **pass** the
service gives it:

| Pass | When | A start |
| --- | --- | --- |
| `plus` | the pair has Plus | goes; the free one stays unused |
| `open` | Plus is `closed`, the place is off for the caller, or the caller is below 1.2 | goes; it is the free one if there is none yet |
| `metered` | Plus is offered and the pair has none | goes only if the free one is unused (it becomes this one) or is this one |

The same start again (a retry: the same round, episode or entry id) always goes. A refused start is
**403 `InvalidRequest`**, an `ApiError` case app 1.0 decodes, and only a caller at or above 1.2 can
meet it: below 1.2 the pass is always `open`. No response app 1.0 or 1.1 decodes changes:
`PairGamesResponse`, `StoryResponse`, `RecordCatEventResponse` and `ApiError` are as they were.

Where each start is checked: the pair room's `PairGamesRoom` on a `Start` decision for a Plus kind;
its `StoryRoom` on a `Write` into an episode no member has a mark in; and for a hide, the cat service
claims the free game through the room before it records the `MouseHidden` entry.

### Flag

| Key | Kind | Default | Gates |
| --- | --- | --- | --- |
| `play-place` | flag | off | the chest in Release and `GET /v1/play`; with targeting `minAppVersion: 1.2`. The dev stage ignores it, as it ignores `plus`. Off for a caller, every start passes `open`: nothing is locked |

Turned on only by the owner, with `plus`, for the review that ships them. Never on outside dev before.

### Events

`PaywallShown` gains the place `games-chest` (its detail is an id, so no server change). Game starts
and ends are the server's `GameStarted` and `GameFinished` (analytics, [analytics.md](analytics.md)),
not added here.

## Which games tell a partner's move

| Game | News | From |
| --- | --- | --- |
| Hide & seek | the partner hid the mouse for you | `MischiefModel.theirs` |
| Draw & guess | the partner drew you a riddle | `DrawGuessModel.phase == .guess`; Home loads the round while the place is on |
| The mystery | the partner found a clue, named a suspect or watched the ending | the partner's latest `CaseMark` |
| Sudoku for two, A way up | none yet | the room socket's moves reach only an open game screen (`PuzzleRelay`); the sheet says only that the partner is here now |

Who knows who stays on the Us tab only.

## Looking at it without a partner

A Debug build takes `-labs.gamesInRoom YES -playNews "Sam hid the mouse for you"`: the chest glows for
that one made-up move until the sheet is opened once. `-playAccess locked` (or `freeGameLeft`,
`plus`, `free`) shows every Plus game with that access, to look at the sheet's states.
