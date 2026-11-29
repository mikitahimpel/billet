# Puzzles for two

Two co-op puzzles on the Us tab's Games shelf, behind the `pair-puzzles` experiment (off by default,
`draft`). Both are one board in the pair's room: either partner plays it alone at any hour, and when both
have it open each sees where the other's finger is. Neither pays coins, has a clock, expires or keeps a
score between the two. They continue [minigames.md](minigames.md) (idea 27, "If it fits", and the
"two-minute break" and "lazy morning" gaps).

| | Sudoku for two | A way up |
| --- | --- | --- |
| Board | 9 × 9, made on the phone from a seed and a level | a 6 × 8 shelf, made from a seed |
| Who moves | either partner, any cell | each partner places only their own things; either takes anything off |
| Done | every cell right | every thing on the shelf and the cat can still climb from the door to the nook |
| Help | Pencil marks; "Ask the cat" puts a paw on wrong digits, never fills one | "Ask the cat" draws where one of your things goes |
| Kind mistakes | a clash is a dotted line, never refused; wrong digits are found only when asked | a refused spot says why; closing the way up only makes the cat worried |
| Ids | `s-<g\|s\|t>-<seed hex>` | `w-<seed hex>` |
| Code | `FeaturePuzzles/Sudoku` | `FeaturePuzzles/Shelf` |

## How the two phones agree

The server knows no rules. `/v1/pair-games` keeps one log of moves per game (`pair_game_moves` in the
pair's room): a `start` opens a new round in place of the old one, every other move is numbered after the
last, and a retried move id is kept once. Each phone replays the log over the puzzle it made from the round
id, so both draw the same board; a later move on the same cell wins.

- **Sending.** `PuzzleSync` sends a phone's moves one at a time in the order they were made, so two quick
  changes to one cell arrive as meant. A move that fails waits on the phone ("Saved on this phone") and
  goes when the socket opens again.
- **Live.** The room relays `GameMoved` to every socket that resumed with `games: true` and `GameCursor`
  (the cell, or the thing held) to the partner's. A relayed move that skips a number makes the phone fetch.
  Older builds never resume with `games: true`, so they get none of it.
- **Without a partner** (or a server) both games run on `LocalPuzzleRounds`, kept in the app's defaults,
  and A way up gives both hands to the one phone, to pass between two people on a sofa.
- **Same board on every build.** The generators shuffle with their own Fisher–Yates over `SeededRandom`,
  not the standard library's, and `SudokuPuzzleTests.theGeneratorIsPinned` pins one output.

## Sudoku levels

The grader solves the way a person does. **Gentle**: naked singles finish it (38 givens or more).
**Steady**: hidden singles are needed (about 30). **Tricky**: singles get stuck (about 24); pencil marks
and a chat are the way through. Every puzzle has exactly one solution, checked by a solver that counts to
two, and its givens are symmetric under a half turn.

## Why A way up is not Tetris

The brief allows "something like pair Tetris" only as far as fitting blocks goes. A way up shares
nothing that The Tetris Company protects or that makes Tetris Tetris:

- **No falling and no well.** Nothing moves by itself. There is no gravity, no drop speed, no 10 × 20
  playfield; the shelf is 6 × 8 and pieces are put exactly where a finger taps.
- **No tetromino set.** Pieces are cut at random from each shelf, one to five squares, named things (a
  guitar, a lamp, mugs), mostly not four squares and never the fixed set of seven.
- **No lines cleared, no score, no clock, no game over.** The goal is the opposite of filling rows: the
  pair must leave an unbroken path of empty squares for the cat to climb.
- **Its own look.** A warm shelf with planks, the pair's two colours and object pictures; none of the
  bright bevelled single-colour blocks, the colour scheme per shape, the music or the name.
- **Co-op by ownership.** Each partner holds different things and only they can place them, so the two
  have to talk about who goes where. That is closer to a packing puzzle than to any falling-block game.

## Reaching it in a Labs build

Settings → Labs → Games → **Puzzles** shows both posters on the Us tab whatever the experiment says; it
starts on in a Labs build. A Release build without Labs follows the server only, and the experiment is
off, so nothing changes there.

## Not done yet

- No push for a partner's move: the minigames doc allows "a turn is the only push", but neither game has
  turns that wait on one person, so none is sent.
- No kept gallery of finished boards beyond the last one shown in the game.
- Events (`SudokuSolved`, `ShelfPacked`) are not reported yet.
