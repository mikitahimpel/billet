# Games next

Which games exist, which can be switched on, and seven new games for two. A proposal, 2026-12-04.
It continues [minigames.md](minigames.md) (40 ideas, two prototypes) and
[pair-puzzles.md](pair-puzzles.md), and keeps their kind rules: nothing expires, no nag, no tally
between the two, no daily coin, safe for 13 to 17.

**Horoscope:** postponed by the owner (2026-12-04). Not designed here.

**The short version.**

- Twelve games are on `main`. Five ship today; **Puzzles for two** (Sudoku for two, A way up) is the
  fastest to switch on: built end to end with a server and a flag, walked live and alone on two
  Simulators (#1192). Switch it on for app 1.2 and later only (`minAppVersion`): 1.1.1 has the
  broken hint in A way up.
- Owner's rules for new games: time with the partner, the cat is scenery, nothing pops over a game,
  no copied games. Of the seven below, build first **Two keys**, **Meet in the middle** and
  **Dots and boxes**. All three are free, by turns, work across two cities, and have their rules in
  Foundation-only code tested on the pc.
- Two keys and Dots and boxes need no new server shape: they are new kinds on the existing
  `/v1/pair-games` move log. Meet in the middle needs one small new route for words.

## 1. What is on main

Read from `main` at `d69104c5`. "Labs build" is a TestFlight build made with `labs: true`
(`BILLET_LABS=YES`); App Review never gets one.

| Game | For | State | To switch on | Broken or not verified |
| --- | --- | --- | --- | --- |
| Feed, water, laser, brush | solo, the cat's care | shipped | — | — |
| Who knows who | two, by turns | shipped | — | closes at midnight, the one clock on a partner |
| Draw & guess | two, by turns | shipped | — | English words only |
| Pick tonight, date swipe | two | shipped, `pick-tonight` on | — | — |
| **Sudoku for two, A way up** | two, live or alone | built, server and app; `pair-puzzles` off | start the experiment; Labs build shows them already (Labs › Games › Puzzles, on by default) | walked on two paired Simulators against dev (#1192): moves, cursors, presence, solve and pack work live; the hint in A way up and the alone wording are fixed in 1.2, so target `minAppVersion` 1.2; large text not walked; no events, no push; `/v1/pair-games` reaches prod only with its next deploy |
| Hide & seek (Mischief) | two, by turns | built; `mischief` off | set `minAppVersion` 1.2, then start the flag; Labs › Modes › On | the mouse is drawn, both rooms have spots, the find is the seeker's tap with the hider's clue and warm or cold; the cat only watches (#1193) |
| The mystery (the secret life) | two, split clues | built, five episodes and a finale ([secret-life.md](secret-life.md)); `story` off | start the experiment (new pairs only); Labs › Modes › On, "Next clue at once" | ends after five cases by design; the next case opens the day after both named a suspect |
| Tricks (Cat school) | solo | built; `cat-school` off | start the flag; Labs › Modes | not a game for two: the cat is the mechanic. Leave off |
| Night raid | two, one phone | Labs prototype, no server | Labs › Games | nothing kept; cat against keeper |
| Fold and draw | two, one phone | Labs prototype, no server | Labs › Games | nothing kept; bottom lines miss the fold by a few points; Twogether ships "Fold" |
| Pack for two | two, one phone | Labs prototype, no server | Labs › Games | nothing kept; "Send it back" tested, not walked |
| Games in the room | the place, not a game | Labs switch `labs.gamesInRoom`, off | Labs › Games; no remote flag, so it cannot reach Release | glow and sheet seen only in Debug |
| Checkers ([checkers.md](checkers.md)) | two, by turns | built; `checkers` off | start the flag; Labs › Games › Puzzles | added after this survey (1.2, #1191) |
| Games cabinet (#1043) | the place | open draft, "do not merge" | owner's word | cubby glows not driven by game state; not seen (no motion check, Mac disk) |

**Fastest to ship to real pairs:** Puzzles for two (walked, #1192; two events, a large-text look,
then the experiment for 1.2 and later). **Next:** Hide & seek (finished in #1193; waits for 1.2 on both phones). Fold and Pack need a server
round like Draw & guess before they are more than a sofa toy.

## 2. What comparable apps ship

Read 2026-12-04.

| App | Games named on its App Store page | Paid? |
| --- | --- | --- |
| Twogether (id6768528982) | Match, Word Link, Lexicon, Doodle, Fold, Twenty Questions; release notes add Our Word (five letters), Same Sky (weekly photo), Hold On (live) | free: "every game" |
| Candle (id6743355635) | Who's More Likely, Draw Duel, Love Letters (tiles), Perfect Pair, Chess | not stated per game |
| Paired (id1469609343) | none named: "Our games and quizzes" | in Premium |
| Love8 (id6448163027) | none found; a shared pet, moods, messages (search summary, page not opened) | — |

What follows: word and drawing games are taken (Twogether has six), so our Fold and a Twenty
Questions game would be the third copy of a thing. Nobody lists a co-op logic game, a classic board
game by turns except Candle's chess, or a game built on two different halves of information.

## 3. Seven new games

Each in its own flag, off; on in dev and Labs builds. All free ([plus-pair.md](plus-pair.md): "Don't
limit games"). None pays coins beyond the existing `games` cap. Each opens from the Us shelf and the
play place, full screen; results are part of the game screen, never a popup over it.

| # | Game | What the two do | Sync | Apart | Sitting | Comes back for | Build | Rules on pc |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | **Two keys** | One lock of four dials. Each holds four different clues; the lock opens only when every clue of both is true, so they must tell each other | either: live, or by turns | yes | 3–6 min | the partner turned a dial | M, 3 days | yes |
| 2 | **Meet in the middle** | Both type a word at once. Next round each types a word "between" the last two. Done when both type the same word | by turns, hidden until both | yes | 1–3 min | the partner's word waits, sealed | S–M, 3 days | yes |
| 3 | **Dots and boxes** | The paper game: draw a line, close a box, go again. The starter swaps every game | by turns | yes | 30 s a move | it is your move | M, 3 days | yes |
| 4 | **Three things moved** | Take a photo, change three things, take it again. The partner finds them | by turns | yes | 2 min | a photo waits | M, 4 days | hit test yes; photos no |
| 5 | **Two lanterns** | Each moves their own lantern through a dark maze; a plate under one opens a gate for the other | either | yes | 3–5 min | the partner moved | L, 6 days (levels + solver) | yes |
| 6 | **Tandem pen** | One pen: one partner steers left-right, the other up-down. Trace a shape together | live, or one phone | live only | 1 min | asks for both at once | M, 4 days | scoring yes |
| 7 | **Our tale** | By turns lay a picture card and one line from chips; eight cards make a little book kept on the board | by turns | yes | 1 min a card | the story moved | M + art (120 cards) | yes |

Not copied: Dots and boxes is a public-domain paper game, played under its generic name and our own
look. Two keys is a logic grid with split clues, not a feedback code game: a wrong try never says how
many dials are right. Meet in the middle is a party game with no owner, built under our name.

**Ranked:** Two keys (fits every rule, no content, no new server shape, nobody ships it), Meet in the
middle (the funniest, tiny, needs words on the server), Dots and boxes (the proven "a move waits"
loop, cheap on the move log). Then Three things moved, Two lanterns, Tandem pen, Our tale.

## 4. The first three

### Two keys (`two-keys`)

- **Board.** Four dials, six symbols each (moon, leaf, star, key, drop, shell) in the pair's two
  colours. Made on the phone from a seed and a level, like Sudoku: a code, then eight clues chosen so
  all eight allow exactly one code and either partner's four allow at least six.
- **Clues** say where things are, never how many are right: "Slot 2 is not a leaf", "The moon is left
  of the star", "Exactly one shell", "Slots 1 and 4 match".
- **Who moves.** Either turns any dial. Each sees ticks on their own clues only; the partner sees a
  count ("Sam: 3 of 4 happy"). The lock opens when both counts are full.
- **Wire.** `game: "keys"` on `/v1/pair-games`; `start` with round id `k-<g|s|t>-<seed hex>`, `set
  [dial, symbol]`. The server knows no rules, as for Sudoku. A build that does not know `keys`
  ignores the round.
- **Levels.** Gentle: 3 dials, 5 symbols. Steady: 4 and 6. Tricky: 5 and 6.

### Meet in the middle (`meet-middle`)

- Round one: each types any word. Both sealed until both are in. Then both see the pair ("ocean",
  "pizza") and each types a word between them ("tuna"?). Repeat until the two words match. The
  record is kept: the chain of words and how many rounds.
- One open game per pair; a sealed word sends one push: "Sam has a word. Yours?"
- **Wire.** New route `/v1/meet` (words are text, the move log carries only integers): `POST` a word
  for round `n`, `GET` the game; the server reveals round `n` only when both words are in. Words: 1 to
  24 letters, one word, the notes' report and block apply.
- **Matching** on the phone and the server alike: case, accents and a final plural ignored.

### Dots and boxes (`dots`)

- 4 × 4 boxes (5 × 5 dots). Lines in the drawer's colour; a closed box takes their colour; who closes
  a box goes again. The game's end shows the board and "7 – 9", nothing kept beyond the last three
  boards. No running tally.
- **Wire.** `game: "dots"`, `place [line]`; one push per move: "Your move in Dots and boxes".

## 5. Screen copy

Two keys

| Where | Copy |
| --- | --- |
| Poster | **Two keys** · One lock, two halves of the clues. |
| Start | Pick a lock · Gentle · Steady · Tricky |
| First open, once | You each hold different clues. Tell each other what yours say. The lock opens when every clue is true. |
| Own clues header | Your clues |
| Partner line | {Name}: {n} of {m} clues happy |
| A clue that is broken | (the clue in the warning colour, no text added) |
| Opened | Open! You two did it in {moves} turns of a dial. · New lock |
| Alone, no partner | Playing alone: you hold both halves. |

Meet in the middle

| Where | Copy |
| --- | --- |
| Poster | **Meet in the middle** · Two words, one guess at what lies between. |
| Round one | Type any word. {Name} does the same. |
| Next rounds | Between **{word A}** and **{word B}** is… |
| Sealed, waiting | Sealed. You'll both see the words when {Name} sends one. |
| Push | {Name} has a word. Yours? |
| Met | You met at **{word}** in {n} rounds. · Play again |
| Refused | One word, letters only. |

Dots and boxes

| Where | Copy |
| --- | --- |
| Poster | **Dots and boxes** · Close a box, go again. |
| Your move | Your move |
| Their move | {Name}'s move |
| Push | Your move in Dots and boxes |
| End | {Name} {a} · You {b} · New game ({Name} starts) |

## 6. Build plan

Each PR alone, behind its flag, off on stage and prod.

1. **Labs reach (tonight).** Every built game reachable in a Labs build without a switch: the
   modes default to On in Labs, Games in the room on in Labs. No server change.
2. **Two keys, model.** `FeaturePuzzles/Keys`: generator, solver that counts to two, clue split,
   machine with its transition table; Foundation only; pc tests. `keys` added to `PairGameKind`.
3. **Two keys, screen and flag.** `two-keys` experiment (`off`), `KeysScreen`, poster, play place
   entry; on in Labs.
4. **Dots and boxes.** Model and screen on the move log, `dots` kind, flag, the push.
5. **Meet in the middle, server.** `/v1/meet` in the pair room, contract, tests; ignored by 1.0.
6. **Meet in the middle, app.** Model, screen, push copy, flag.
7. **Puzzles for two to real pairs.** A look at the largest text size, `SudokuSolved` and
   `ShelfPacked` events, then the owner starts `pair-puzzles` with `minAppVersion` 1.2.

Apps 1.0 never call these routes or kinds; no shape it decodes changes.

## 7. Open questions

| Question | Recommendation |
| --- | --- |
| Keep Fold and draw now that Twogether ships Fold? | Keep it in Labs; spend on Two keys first. |
| Should Hide & seek ship with the cat's pounce as the find? | Done (#1193): the mouse is drawn, the find is the partner's tap, the cat only watches. |
| Tricks (Cat school): a game for two? | No. Leave `cat-school` off, or move it out of the games list. |
| Do games go on the Us shelf, the play place, or both? | Both while the play place is in Labs; the play place alone once its flag ships. |
| Pay coins for the new games? | No: they are free and earn nothing beyond the `games` cap. |
| Live presence (cursors) for Two keys? | Yes, the puzzles' `GameCursor` already carries it; no new frame. |
| Merge the games cabinet (#1043)? | Not before game state drives the cubbies and someone has seen it move. |

## Sources

Read 2026-12-04: [Twogether](https://apps.apple.com/us/app/id6768528982),
[Candle](https://apps.apple.com/us/app/id6743355635),
[Paired](https://apps.apple.com/us/app/paired-couples-relationship/id1469609343),
[Love8](https://apps.apple.com/us/app/6448163027) (search summary only; its page was not opened).
Code: `packages/backend/flags/src/experiments.ts`, `apps/ios/Nooki/UI/Settings/LabsSections.swift`,
`packages/contracts/domain/src/pair-game.ts`; PRs #1021, #1022, #1034, #1042, #1043.
