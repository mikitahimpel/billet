# Games in the room

A first, deliberately small version of the pair's games living in the Living room. Behind
Settings > Labs > Games > **Games in the room** (`labs.gamesInRoom`), off by default and off in
Release; with it off nothing changes.

- **The place** is the Living room's low chest by the left wall (`base-nightstand`, "Nightstand" in
  Decorate, the one with the candle). No cat spot, visit or hide climbs it. Nothing is added to the room.
- **A tap** on it opens "Play together": what is going on first, then the games to start. Each game
  opens through its own way in: Sudoku for two, A way up and Draw & guess as their Us screens, Hide &
  seek as its sheet, the mystery as its case file. A game is listed only when its own flag allows it
  (`PuzzlesGate`, `mischiefOn`, the mystery's book). The Us tab's shelf is unchanged.
- **The news** is the chest itself: a warm point light low on its side facing the room, up for the first
  look at something new (`PlayPlaceMachine.firstLook`), then low until the sheet is opened, which marks
  everything it shows as seen. Reduce Motion holds it at one level. No text, badge or tag over the room.
  The perf tiers that keep only the widest light leave this one on (`PlayGlow.name`).
- **VoiceOver** finds the chest as a button, "Play together", whose value says what waits.
- **Decorate**: the light and the tap follow the piece wherever it stands; while it is stored there is no
  place. The Bedroom has none.
- The sheet explains itself once, the first time it opens (`play.memory`).

## Which games tell a partner's move

| Game | News | From |
| --- | --- | --- |
| Hide & seek | the partner hid the mouse for you | `MischiefModel.theirs` |
| Draw & guess | the partner drew you a riddle | `DrawGuessModel.phase == .guess`; Home loads the round while the switch is on |
| The mystery | the partner found a clue, named a suspect or watched the ending | the partner's latest `CaseMark` |
| Sudoku for two, A way up | none yet | the room socket's moves reach only an open game screen (`PuzzleRelay`); the sheet says only that the partner is here now |

Who knows who stays on the Us tab only.

## Looking at it without a partner

A Debug build takes `-labs.gamesInRoom YES -playNews "Sam hid the mouse for you"`: the chest glows for
that one made-up move until the sheet is opened once.
