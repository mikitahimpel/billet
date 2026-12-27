# Checkers

Checkers for two on the Us tab's Games shelf and the play place, behind the `checkers` flag (kind flag,
`off`, `draft`). The pair plays one game by turns, each from their own phone, in two cities or on one sofa;
the partner is told when it is their move. Nothing is timed, nothing expires, no coins, no tally between
games: the end shows the board and who won, and the next game swaps who moves first. The cat is not in it.

It is the public-domain board game under its generic name, drawn in our own look: flat warm squares, discs
in the pair's two colours (honey for this phone, lilac for the partner), a crown for a king.

## Rules: English draughts

The World Checkers Draughts Federation rules for English draughts ("checkers" in the US), on the 32 dark
squares of an 8 × 8 board:

- Twelve men each. Dark moves first; each phone draws its own men at the bottom.
- A man steps one square diagonally forward. A king steps one square diagonally either way. Nothing flies.
- **A capture is compulsory.** A man jumps forward only; a king either way. Any capture may be chosen, not
  only the longest, but a piece that has captured keeps jumping while it can.
- A man that reaches the far row is crowned, and that ends the turn.
- A side with no piece left or no step to make loses. Forty turns each without a capture or a man moving is
  a draw.

Russian draughts (шашки: men also capture backwards, kings fly along a diagonal) would be a second rule set
in `CheckersBoard`; not built.

## Code

| Part | Where |
| --- | --- |
| Rules, Foundation only | `FeaturePuzzles/Checkers/CheckersBoard.swift` |
| Replay of a round's moves, who plays which side | `FeaturePuzzles/Checkers/CheckersGame.swift` |
| Screen state | `FeaturePuzzles/Checkers/CheckersMachine.swift` (closed, loading, intro, playing, over) |
| Tests (run on the pc) | `Tests/FeaturePuzzlesTests/CheckersTests.swift` |
| Sheet and board | `apps/ios/Nooki/UI/Puzzles/CheckersScreen.swift`, `Room/Games/CheckersBoardCanvas.swift` |
| Gate | `CheckersGate` in `apps/ios/Nooki/Model/PuzzleLink.swift` |

## On the wire

`game: "checkers"` on `/v1/pair-games`, the move log the puzzles use ([pair-puzzles.md](pair-puzzles.md)).
No new route or table; the server knows no rules.

- `start [first]` with round id `c-<16 hex>`: `first` 0 gives the starter dark, 1 gives it to the partner.
  After a finished game the one who moved second last time starts.
- `place [from, to]`: one step of a piece, squares 0 to 63 in reading order from light's back row. A turn of
  several captures is several steps. Both phones replay the log and skip a step that is not legal or not the
  mover's, alike.
- `handsOver: true` on a move request (optional, not stored) says the move ends the mover's turn. The room
  then queues a `game-turn:<game>:<round>:<n>` delivery: one alert push, "Your move in Checkers", to the
  other member, dropped if they have moved since or a new game replaced the round. One collapse id per
  round, so only the latest stays on screen. Older servers ignore the field.

Apps that do not know `checkers` drop its round (`decodeLossyArray`) and its socket frames.

## Without a partner

On a phone without a partner both sides are played from it, passed between two people ("Honey's move",
"Lilac's move"), kept in `LocalPuzzleRounds` like the puzzles. No push.

## Not done

- No "your move" status on the Us shelf poster; the poster says only that it plays by turns.
- No VoiceOver walk yet; every dark square is an element with its piece and a tap action.
- Russian rules (above).
- A sheet left open while the pair forms keeps its one-phone game, under the pair's labels, until it is
  closed and opened again; then it shows the pair's round.
