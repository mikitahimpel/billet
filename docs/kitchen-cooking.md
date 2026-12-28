# Kitchen: cooking for two

The pair cooks dishes in the kitchen corner, one small game per technique, and sends a finished
dish to the partner's phone. Issue #1200, milestone 1.2. Behind the `kitchen` flag, off; with it
off nothing in the app changes (the feed and water games keep today's `KitchenSet`).

The kind rules of [minigames.md](minigames.md#4-the-kind-rules) hold: nothing expires, no timer
outside a game, no nag, no tally between the two, safe for 13 to 17. The one push is a dish that
arrived. Owner's rules from [games-next.md](games-next.md): time with the partner, the cat is
scenery, nothing pops over a game, no copied games.

## The loop

1. **Open the kitchen** from the play place or the Us shelf (poster "Kitchen", a plated dish as
   its picture). A sheet shows the recipe book: what is on the table for you first, then recipes
   by tier, locked ones with the appliance they need.
2. **Cook.** The corner opens; each step of the recipe is one minigame on the counter. A step ends
   with a score (0–100) and, for heat steps, whether it burnt. Between steps the food moves on
   (raw, chopped, cooked or burnt) and stays on the counter.
3. **Plate.** The last step lays the parts on a plate. The dish gets 1 to 3 stars from the mean
   score; a burnt part makes it a burnt dish, which still plates (and is funny).
4. **Send or keep.** "Send to {Name}" puts it on the partner's table and sends one push; "Keep it"
   leaves it in your own kitchen. On one phone without a partner only Keep shows.
5. **The partner** gets "A dish is waiting for you in the kitchen". The kitchen's table holds it
   under a cloche; a tap lifts it, shows who cooked it and the stars, and offers two reactions:
   Yum, and Heart (Haha for a burnt dish). The cook sees it under "You sent" in the sheet.

A finished dish journals one `GamePlayed { game: "cook", won: true }`, so it pays inside the
existing `earn.games` cap (4 a day) and nothing more. No server change for coins.

## Recipes

A recipe is a list of steps; a step is a minigame on one or two foods. Tiers are set by
equipment, never by level or time played.

| Tier | Recipe | Steps | Needs |
| --- | --- | --- | --- |
| Free | Garden salad | chop tomato, chop cucumber, plate | — |
| Free | Fruit cup | chop strawberry, chop banana, plate | — |
| Free | Cheese sandwich | chop tomato, chop cheese, plate (bread) | — |
| Stove | Pancakes | whisk batter, fry and flip, plate | stove |
| Stove | Egg on toast | fry egg, plate (bread) | stove |
| Stove | Tomato soup | chop tomato, chop carrot, stir, plate | stove |
| Oven | Cookies | whisk dough, bake, plate | oven |
| Oven | Fish and potatoes | chop potato, bake fish, plate | oven |
| Mixer | Strawberry cake | mix batter, bake, plate | mixer, oven |
| Blender | Smoothie | chop banana, chop strawberry, blend, plate (glass) | blender |

Ten recipes, twelve foods. Each recipe has a fixed id (`RecipeID`, 0–9) that travels in the move.

## The minigames

Each is a `GameStage` in the kitchen corner (as `FeedStage`), with its rules in Foundation-only
code (`FeatureKitchen`) tested on the pc. The mechanics are generic ones from the cooking-game
genre on Steam; the look, food, names and layout are ours, and no single game is recreated.

| Game | Gesture | Mechanic | From the genre | Needs |
| --- | --- | --- | --- | --- |
| **Chop** | tap | A knife sweeps over the food; tap when it is over each dashed line. Close taps score, a miss leaves a ragged piece | timing taps in rhythm games | — |
| **Whisk** | circle | Draw circles in the bowl; keep the pace needle in the green band until the bowl is smooth | gesture-speed games | — |
| **Fry and flip** | hold, swipe up | Hold to keep the heat in the band; the underside browns along a bar; swipe up to flip in the golden window, then the other side | heat management and a timing window | stove |
| **Stir** | circle | The pot's heat creeps up; stir to cool it into the band; drop the next food in when the bubbles show | keep-the-pot-from-burning | stove |
| **Bake** | tap | The tray browns through the oven's window along a bar that does not stop; tap Open in the golden window. Too late burns | one-shot timing | oven |
| **Mix** | drag | A speed lever on the mixer; keep the batter's ripple in the band while the parts go in in the order the ticket shows | order tickets, combining steps | mixer |
| **Blend** | tap | Each tap is a pulse; chunks shrink; too many taps in a row and the lid lifts and spills | press-to-fill with an overflow | blender |
| **Plate** | drag | Drag the parts onto the plate in the ticket's order, then one garnish | order tickets | — |

**Scoring.** Each game gives 0–100. Heat steps (fry, stir, bake) burn when the bar passes the
end: score 0 and the food's burnt state. Stars: 3 at a mean of 80 or more, 2 at 50, else 1. No
step has a fail screen; the game always reaches the plate.

**Teaching.** The hand cue (`GameCue`) shows the gesture on the thing to touch until the first
touch, as in the feed game. The goal line sits in the deck's hint row. Haptics: a tap on a good
cut or flip, a stroke while whisking or stirring, the thump on a burn, success on plating.

## Appliances

Bought in the Shop's Kitchen section for coins, one-time and the pair's, like a stamp
([economy.md](economy.md#stamps-and-seals)). Each stands in the kitchen once owned.

| Appliance | Coins | Opens | Why the price |
| --- | --- | --- | --- |
| Stove (with pan and pot) | 90 | pancakes, egg on toast, soup | a mid piece, about a week of full play; the first unlock |
| Blender | 120 | smoothie | |
| Stand mixer | 160 | cake (with the oven) | |
| Oven | 240 | cookies, fish, cake | the big one, about three weeks |

All four are 610 coins, about seven weeks of full play, against the pricing anchor's "a premium
piece in four weeks or more". Free tools (cutting board, knife, bowl, whisk, plates, glass) are in
every kitchen.

**Wire.** A new order offer, `Appliance { appliance }`, on `POST /v1/shop/orders`, as `Postage`:
idempotent by order id, refused while the balance is short or once owned, ledger `ref`
`appliance-<id>`. The pair's owned appliances come back in `ShopResponse.appliances` and live in
the room's `owned_appliances` table. Prices live in `packages/contracts/domain/src/kitchen.ts`.
They are left out of `coin-pacing.test.ts` and `coin-packs-economy.test.ts`, which pin the room
pieces, inks and postage the packs were sized against; add them there when the owner sets the
pack sizes again. Appliances are not in Plus parcels and not kept through a re-pairing. The
server does not check a dish against appliances: what a pair cooks is cosmetic.

## Sending a dish

No new route and no new table: a new kind, `kitchen`, on the `/v1/pair-games` move log, and the
turn alert the checkers PR (#1198) adds.

- **One table per pair.** The kitchen's round is long-lived, with a fixed id, `table-1`. Either
  phone sends `start` when it finds no round; two phones starting at once send the same id, which
  the room keeps once. When the round is full (4000 moves) the next is `table-2`, and so on.
- **Serve:** `place [recipe, stars, burnt, garnish]` with `handsOver: true`. The room stores it
  and queues the `game-turn:kitchen:table-1:<n>` alert to the other member: "A dish is waiting for
  you in the kitchen", thread `pair-games`. The server knows no recipes or names.
- **Taste:** `set [n, reaction]` by the receiver: dish `n` was opened, reaction 0 Yum, 1 Heart,
  2 Haha. No push for it.
- **Keep it** is local only (the phone's own counter, the last three dishes).
- **Offline.** A dish served or tasted before the table has loaded, or while the room cannot be
  reached, waits on the phone and goes as soon as the table opens. The cook's plate says "Sending
  to {Name}…" and turns to sent only when the room has kept the move; until then it shows "Not
  sent yet" with Try sending again, which resends the waiting dish rather than serving a second.
  A dish that waits can no longer be kept instead.
- **Fetched, not relayed.** Home opens the table while the kitchen is on and fetches it again
  whenever the app comes to the front (a push opened, too) and when the sheet opens. The room
  socket's relay goes to the one game screen open (`PuzzleRelay`), so the kitchen does not take it.
- **The push** collapses per round (`t-kitchen-table-1`): two dishes sent while the partner was
  away show as one alert, and the sheet lists both. A dish's alert is dropped once the partner has
  made any move on the table since, as for a game turn.
- A build that does not know `kitchen` drops its rounds, as with `keys` and `checkers`.
- A table round holds 4000 moves; at 3990 the next dish starts `table-2`, which replaces the old
  round on the server, untasted dishes in it included. About 2000 dishes each, so not soon.

The table shows dishes for me (served by the partner) not yet tasted first, then the last three
tasted. Nothing expires; an untasted dish waits for good.

## What the cat does with food

She is scenery, as in the other games: she sits on her stool by the counter while you cook, looks
at the counter during a step and up at you when it ends. A dish that arrives brings her to the
table to sniff the cloche. Fish, egg and cheese dishes make her hop and look up hopefully; a burnt
dish makes her sniff and turn away; sweet dishes she ignores. She never eats people food, nothing
fills her needs and no coin depends on her.

## The kitchen scene

A new set, `CookingKitchen` (`apps/ios/Nooki/Room/Kitchen`), for the corner when the flag is on
and a recipe is cooking: a counter run along the back wall with a cutting board station, a sink,
a hob niche, an oven niche under the counter, two spots on the worktop for the mixer and the
blender, open shelves of jars and plates, a window, a pendant, and a small round table with two
chairs on the right where dishes for you wait. An appliance not owned leaves its niche as plain
cabinetry, so a new kitchen never looks unfinished.

**3D.** Everything is clay geometry built in Swift, as `KitchenSet` is: boxes, cylinders,
spheres, tori and turned profiles (pots, bowls, eggs, berries) merged per material (`MeshBatch`),
with baked contact blobs and no shadow maps. Every food has five looks (raw, chopped, cooked,
burnt, plated) made from one shape and its state, so twelve foods are sixty models without sixty
files; each recipe has its served dish. `tools/kitchen-props` compiles the same builder files on
the Mac and renders, with SceneKit, contact sheets of every prop, food state, dish and the whole
kitchen, and the transparent pictures the Shop and the recipe book show
(`Resources/Kitchen/Kitchen_<id>.webp`):

```sh
tools/kitchen-props/run.sh <out-dir> [props|foods|dishes|dishes-burnt|kitchen|icons] [--tile <px>]
```

| Props | Foods | Dishes | The kitchen |
| --- | --- | --- | --- |
| ![](images/kitchen-cooking/props.webp) | ![](images/kitchen-cooking/foods.webp) | ![](images/kitchen-cooking/dishes.webp) | ![](images/kitchen-cooking/kitchen.webp) |

## The flag

- Server: `kitchen`, kind flag, variants `off`/`on`, default `off`, `draft`. Delivered by
  `GET /v1/flags`; a build without it ignores it.
- App: `GameMode.kitchen` (`HomeState.kitchenOn`) follows the flag; in a Debug or Labs build
  Labs › Modes › Kitchen can force it on or off on one phone. Off: no poster, no play-place
  line, no Shop chip, no table fetch, and the feed and water games keep today's kitchen.
- Debug only: `-kitchen.on YES`, `-kitchen.owned all` and `-kitchen.visit cook:<id>` or
  `taste:<id>` (`KitchenLaunch`), to walk every step in a Simulator.
- Release builds never see the Labs switch ([release-flags.md](release-flags.md)). Stage and prod
  stay `off` until the owner starts the flag.

## Build plan

1. **Doc and 3D.** This doc, the prop and food builders, `tools/kitchen-props`, contact sheets.
2. **Contracts and backend.** `kitchen` kind, the alert copy, the `Appliance` offer and prices,
   the `kitchen` flag. Stacked on #1198 for `handsOver`.
3. **App.** `FeatureKitchen` (recipes, the minigame rules, `CookMachine`, `TableMachine`, tested
   transition tables), the stages, the scene, the Shop section, sending and the table, the gate.

## Open questions

| Question | Recommendation |
| --- | --- |
| Cook together, live, one step each? | Later: the move log can carry steps, but by turns first |
| A dish as a note on the partner's widget? | Not now; the push and the table are enough |
| Seasonal recipes as a sink? | Yes, later, free or as cheap recipe cards |
| The old kitchen for feed and water once the flag ships? | Move them into the new kitchen in the same release |
