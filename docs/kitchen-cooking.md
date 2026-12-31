# Kitchen: cooking for two

The pair cooks dishes in the kitchen corner, one small game per technique, and sends a finished
dish to the partner's phone. Issue #1200, milestone 1.2. Behind the `kitchen` flag, off; with it
off nothing in the app changes (the feed and water games keep today's `KitchenSet`).

The kind rules of [minigames.md](minigames.md#4-the-kind-rules) hold: nothing expires, no timer
outside a game, no nag, no tally between the two, safe for 13 to 17. The one push is a dish that
arrived. Owner's rules from [games-next.md](games-next.md): time with the partner, the cat is
scenery, nothing pops over a game, no copied games.

## The loop

1. **Open the kitchen** from the World's room switch in the header: Kitchen is the place after the rooms, and
   the switch carries a dot while a dish waits for you. It is a place, not a game: never in the play place or
   on the Us shelf. Choosing it opens the recipe book and leaves the room chosen: what is on the table for you
   first, then recipes by tier, locked ones with the appliance they need. Closing the corner comes back to the
   room.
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

| Game | Gesture | Mechanic | From the genre | Needs | Why this control |
| --- | --- | --- | --- | --- | --- |
| **Chop** | swipe down or tap | The knife hangs over the food, follows the finger across and settles on the uncut line nearest it; a swipe down or a tap brings it through there, so anywhere on the food is a target. A cut off the food is a miss, and three leave ragged pieces. Each piece cut free tips over onto its cut face | slicing games | — | The real cutting motion at the player's own pace, with the bite felt at the moment of contact; the line the knife is on is lit, and the hand comes back to the next line whenever the player waits |
| **Whisk** | circle | Draw circles anywhere on the screen, any size (the path's turning is read, not its angle round the bowl); the whisk trails the finger on a spring. In the pace band the lumps break one by one, each with a tick; too fast throws drips | gesture-speed games | — | The batter shows how it is going instead of a needle |
| **Fry and flip** | tap or flick, slide | It browns on its own along a bar; tap or flick up to toss it in the golden window and slide the pan under it to catch it. A landing off the middle costs a little and it slides back in; it never falls out | timing window, catch | stove | A toss and a catch is the most physical move in cooking; no hold to keep up |
| **Stir** | tap or drag, circle | Tap the cut food on the island (or drag it) to drop it into the pot, then stir with circles anywhere: the heat creeps up while the spoon is still, and the bubbles and the rumble grow with it | keep-the-pot-from-burning | stove | The food goes in by the player's hand; the pot's sound and feel carry its heat |
| **Bake** | tap or pull down | The tray browns behind the door's window, which glows as it turns golden; tap the oven, or pull the door down from anywhere on its front until it clicks open. Too late burns | one-shot timing | oven | A real door with a catch instead of a button; the glow is the cue |
| **Mix** | tap or flick, slide | Tap or flick each part from the island into the bowl when the batter is ready for it; slide the speed dial in the tray (its right range green, a needle for the real speed) to hold the ripple in the band against the wander. The batter waits for the next part, and the wait is not scored | order tickets, combining steps | mixer | Big targets, notches you can feel, and the parts go in by hand |
| **Blend** | press and hold | Holding runs the motor: the jar shakes and the chunks swirl down into a smoothie. Hold on too long and the lid wobbles, then lifts and splashes; short bursts blend clean | press-to-fill with an overflow | blender | It works like a real blender; the motor's rev under the finger teaches when to let go |
| **Plate** | tap, drag or flick, shake | Tap, drag or flick the parts onto the plate in the ticket's order; a part out of turn bounces back. Then a tap drops the herbs or the heart on, or shake the sprinkle jar over the dish | order tickets | — | Throwing at a plate and shaking sprinkles are toy-like; drag still works for a careful player |

**Scoring.** Each game gives 0–100. Heat steps (fry, stir, bake) burn when the bar passes the
end: score 0 and the food's burnt state. Stars: 3 at a mean of 80 or more, 2 at 50, else 1. No
step has a fail screen; the game always reaches the plate.

**Teaching.** The hand cue (`GameCue`) shows the gesture on the thing to touch, the next line
or the next food, until the touch, and again after a few idle seconds (`GameCoach`); where the moment matters (the toss, the oven door) it shows only once
it is time, so it teaches when as well as how. The goal line sits in the deck's hint row. A miss
is funny, never a failure: the knife thunks, the food wobbles, a pancake lands on the rim and
slides back.

**Feel.** `KitchenHaptics` plays one named Core Haptics pattern per physical moment, following
the Settings switch: the bite of a cut, a soft landing, a tick (a lump, a sprinkle, the whisk's
quarter turns), the click of a detent (the mixer's notches, the oven's catch, the blender's
button), a thump for a funny miss or a burn, and a continuous hum whose strength follows the
pan's sizzle, the pot's boil, the mixer's speed and the blender's motor.

**Motion.** Everything that follows a finger moves through a spring (`Spring`), so it lags,
overshoots a little and settles; thrown things fly an arc and land with a squash (`Flight`).
Cooking browns a food by tint as its bar rises, then cross-fades it into its cooked model;
a burn swaps in the burnt one with smoke.

## Appliances

Ourio Plus brings every appliance; without it each is bought in the Shop's Kitchen section for
coins, one-time and the pair's, like a stamp ([economy.md](economy.md#stamps-and-seals)). Each
stands in the kitchen while the pair has it, bought or through Plus.

| Appliance | Coins | Opens | Why the price |
| --- | --- | --- | --- |
| Stove (with pan and pot) | 600 | pancakes, egg on toast, soup | about 46 days of an active pair's coins; the first unlock |
| Blender | 800 | smoothie | about 62 days |
| Stand mixer | 1200 | cake (with the oven) | about 92 days |
| Oven | 1600 | cookies, fish, cake | about 123 days, the big one |

The prices are the owner's (30 Dec 2026, #1247): very high on purpose, so coins are the long way
round and Plus the short one. An active pair earns about 13 coins a day (economy.md's most, and
prod's minted coins per pair over 14 days), so all four are 4200 coins, about 11 months. Free
tools (cutting board, knife, bowl, whisk, plates, glass) are in every kitchen.

**Wire.** A new order offer, `Appliance { appliance }`, on `POST /v1/shop/orders`, as `Postage`:
idempotent by order id, refused while the balance is short or once owned, ledger `ref`
`appliance-<id>`. The pair's owned appliances come back in `ShopResponse.appliances` and live in
the room's `owned_appliances` table. Prices live in `packages/contracts/domain/src/kitchen.ts`.
They are left out of `coin-pacing.test.ts` and `coin-packs-economy.test.ts`, which pin the room
pieces, inks and postage the packs were sized against; add them there when the owner sets the
pack sizes again. Appliances are not in Plus parcels and not kept through a re-pairing. The
server does not check a dish against appliances: what a pair cooks is cosmetic.

### Ourio Plus

The kitchen's Plus goes through the same access as the chest's games
([games-in-room.md](games-in-room.md#server)). Which items is data, in
`packages/contracts/domain/src/kitchen.ts`: `plusAppliances` holds all four, `plusRecipes` is
empty until the owner picks recipes. `GET /v1/play` answers `kitchen`: every recipe id and every
appliance with its access.

- **Appliances are never locked.** Each is `owned` (bought, the pair's for good), `plus` (the
  pair has Plus: trial, active, ending or grace; it cooks with it without buying) or `buyable`
  (neither: sold at the price above). Buying needs no Plus. When Plus ends, an appliance the pair
  did not buy goes back to `buyable` and no new dish uses it; a dish already cooking is finished,
  as the phone takes the appliances when the dish starts; a bought one stays.
- **Recipes** are `free`, `plus` or `locked`, as a game without its free first one: a listed
  recipe is `plus` with Plus, `free` wherever Plus is closed (the Plus gate; `play-place` off or a
  build below 1.2 answer 404, read as all free) and `locked` where Plus is offered and the pair
  has none. The server knows no recipes, so a locked recipe is the phone's alone.

On the Shop's shelf a `buyable` appliance shows its price and "Free with Ourio Plus", which opens
the Plus sheet at the place `kitchen`; a `plus` one shows "With Ourio Plus". A locked recipe in
the book opens its page (what Plus adds, "See Ourio Plus", "Not now").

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
  reached, waits on the phone and goes as soon as the table opens. Send brings up the result at
  once, "{Dish}, on its way to {Name}", its card and buttons in one entrance: the player is never
  left on a "Sending…" line while the buttons arrive later. A dish that waits can no longer be
  kept instead.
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

**3D.** Food, dishes, tools and appliances are baked models (`Resources/Kitchen/Kitchen_*.usdz`,
loaded by `KitchenArt`), made by `tools/kitchen-art` on the Mac:

- **Foods, dishes and tools** are built in Blender through Baku from parametric surfaces, painted
  from code (mottling, seeds, crumb, browning, char) and baked with a little occlusion into one
  texture each. A food's file holds every look it has as named parts: `whole` (and its `top`,
  the stalk that comes off), the four `piece`s the knife's three cuts make (cut where the chop
  game's lines are, so together they are the whole food and fall from where they were), and the
  looks cooking changes the shape of (`fried`, `pancake`, `cookies`, `toast`, `fillet`, their
  burnt ones). A cut food cooked only browns, by tint. A dish holds its served look and, for a
  recipe with a heat step, its burnt one; the garnishes are their own file.
- **Appliances** are modelled in Sculta (`tools/kitchen-art/sculta`), for exact cuts and one part
  per moving piece (the oven's door and window, the blender's jar, lid, blades and button, the
  mixer's bowl, beater and slider knob, the hob's rings and knobs), then painted and baked in
  Blender like the rest.
- **Furniture** (island, table, chair, stool, shelf) and the room are still clay geometry built
  in Swift (`KitchenProps`, `CookingKitchenLayout`, merged per material in a `MeshBatch`).

Each model keeps a room prop's budget per look: one material, 500–1000 triangles a look, a
768 px texture shared by a food's looks. `tools/kitchen-props` renders the furniture and the
corner with SceneKit.

```sh
nix develop -c tools/kitchen-art/run.sh [appliances|tools|foods|dishes|garnish ...] [--only <id,id>]
tools/kitchen-props/run.sh <out-dir> [props|kitchen] [--tile <px>]
```

The Shop's and the recipe book's pictures (`Resources/Kitchen/Kitchen_<id>.webp`) are rendered
from the same models, in the appliances and dishes runs.

| Foods, every part | Dishes, served and burnt | Tools and appliances | Furniture (Swift clay) |
| --- | --- | --- | --- |
| ![](images/kitchen-cooking/foods.webp) | ![](images/kitchen-cooking/dishes.webp) | ![](images/kitchen-cooking/tools.webp) | ![](images/kitchen-cooking/props.webp) |

| Old clay and the new models | Chopping | Plating | The mixer | The result |
| --- | --- | --- | --- | --- |
| ![](images/kitchen-cooking/before-after.webp) | ![](images/kitchen-cooking/kitchen-chop.webp) | ![](images/kitchen-cooking/kitchen-plate.webp) | ![](images/kitchen-cooking/kitchen-mix.webp) | ![](images/kitchen-cooking/kitchen-result.webp) |

## The flag

- Server: `kitchen`, kind flag, variants `off`/`on`, default `off`, `draft`. Delivered by
  `GET /v1/flags`; a build without it ignores it.
- App: `GameMode.kitchen` (`HomeState.kitchenOn`) follows the flag; in a Debug or Labs build
  Labs › Modes › Kitchen can force it on or off on one phone. Off: no Kitchen in the room switch,
  no Shop chip, no table fetch, and the feed and water games keep today's kitchen.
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
