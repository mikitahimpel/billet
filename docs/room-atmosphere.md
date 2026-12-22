# Room atmosphere

How the room's atmosphere should work in Ourio: the window view, the weather, the season, the time
of day and the light. Also what of it may be sold without breaking the feeling of a real room. A
proposal, 2026-12-23: nothing here is built, and every **Proposal** is the owner's to accept or
change. The owner's own input so far: moving house as a Plus feature, at most one move a week
([section 3](#3-moving-house-plus)).

**The short version.**

- **The world outside is free and alive.** The sky follows each partner's own clock, the season
  follows the calendar, and the weather follows the home's own climate. Nobody buys any of it,
  and it is the same for every pair. It gives a reason to look in: the room is different from
  this morning's.
- **What is sold is things in the room that change the light the way real things do.** A string
  of fairy lights, a floor lamp, a jar of candles, curtains, the window seat. A "lighting" is
  never sold as a filter, and neither is a view.
- **A new view comes only with moving house.** A move is a shared event: both partners agree to
  it, the furniture comes along in boxes, and the cat explores the new place. It is Plus, at most
  once a week. A pair that cancels keeps the home it lives in. Every pair gets one free move.
- **The cat is how the atmosphere is felt.** She watches the rain, warms herself in a lamp's
  pool, loafs more in winter and moves into the first box. Most of this is in her brain already
  and is not being fed.
- **The first slice is weather and season, free, in two weeks, with no art.** Lit pieces come
  next, then moving house.

**What changed my starting point.** The task said 15 views and 6 lightings are built and hidden.
In the code they are not equal ([section 0](#0-what-exists)). The 15 views are drawn and finished,
but the app can show only four of them, through Labs, and only on this phone. The 6 lightings are
names and descriptions with no renderer. The real light in the app is the bedroom's own day and
night, plus one lamp switch. So "already built" means the views and the weather, not the lightings.

## 0. What exists

Read from `main` at `8ed53953`. All screenshots are from a Debug build in the iOS 27.2 Simulator
(iPhone 17 Pro). The window views were also drawn straight from their recipes, because Labs reaches
only four of them.

### The bedroom by the hour

![The bedroom at four hours](images/room-atmosphere/bedroom-hours.webp)

*The bedroom held at 08:00, 14:00, 19:00 and 23:00 (`-cityHour`), in Suburbia, clear weather. The
sky, sun and moon, the colour of the walls and the lamps all follow the hour.*

### The weather in the window

![The bedroom in rain, snow and fog](images/room-atmosphere/bedroom-weather.webp)

*Labs, Window view, Suburbia, at 14:00, with the weather set to rain, snow and fog. Rain and snow
change the street. Fog is a light wash on the glass, and at phone size it is hard to tell from a
clear day. In a release build the weather is always clear.*

### The lamp, and the living room

![The bedroom at night with the lamp on and off, and the living room](images/room-atmosphere/bedroom-lamp-living.webp)

*The bedroom at 23:00 with the lamps on (the default after dark) and switched off with the bulb
button, then the living room, whose light and round window glow are the same at every hour.*

### The 15 views

![The fifteen window views](images/room-atmosphere/views-all.webp)

*Every `WindowView` at its own built-in hour and weather, drawn from its recipe by `FlatWindowView`
at 600 × 420 outside the room (a scratch test, not committed). Drawn this way, without the room
around it, the sky shows bands and the glass's sheen that the room hides. Only the first four, in
the top row, can be reached in Labs, as "Suburbia" (which picks one by hour and weather) or by name.
The other eleven are finished and unreachable.*

![One view at four hours and in three weathers](images/room-atmosphere/views-suburb.webp)

*The summer cul-de-sac recipe at morning, day, dusk and night, then at day in rain, snow and fog.
A recipe takes any hour and weather: the snow puts caps on the roofs, and the dusk lights the street
lamp and the fireflies. This is what makes a free, changing window cheap.*

### What is real and what is a name

| Piece | State | Where |
| --- | --- | --- |
| The bedroom's sky, sun, moon and wall colour follow the **phone's own clock** (sunrise 6.3, sunset 19.3 all year) | shipped | `Daylight.swift`, `CityRoomScene.applyLight` |
| The bedroom's lamp, fairy lights and candle come on with the dark, and a switch turns them on or off from 18:00 to 06:00. Kept **per phone**, not shared | shipped | `BedroomLights`, `HomeView` |
| The living room has fixed light and a fixed window glow, with no view | shipped | `DioramaScene` |
| Release builds show **Suburbia in clear weather**: the summer cul-de-sac by day, the suburb at night | shipped | `WindowChoice.current` |
| **15 window views**, drawn in code: four planes with parallax, life (walkers, a roof cat, cars, shooting stars), rain, snow and fog, drops and frost on the glass | finished, **4 reachable** (Labs, Debug and Labs builds only, stored in `UserDefaults.standard` on this phone) | `apps/ios/WindowViews`, `WindowView.swift` |
| The `window-view` server flag (15 variants) | in the registry and in `RemoteFlags.swift`; **the app never reads it** | `experiments.ts`, `WidgetFeaturesModel` (no caller in the app) |
| **6 lightings** (`amber-lantern`, `off`, `fairy-lights`, `golden-hour`, `neon-night`, `candle`) | **names and descriptions only**: no renderer, no Labs picker; the app never reads the flag | `RoomLighting.swift` |
| Weather: clear, rain, snow, fog | drawn; **no source** (no WeatherKit, no location, nothing seeded) | `ViewWeather`, Labs picker |
| Season | **none**. Snow is modelled on the roof beams all year | `CityRoomScene`, `DioramaScene` |
| Shop pieces that "glow" (Mushroom Lamp 140, Paper Lantern 150) | **do not light**: a placed piece cannot carry a light | `DecorStage.swift`, `RoomPieces.glows` covers only the built-in pieces |
| Bundled light models never sold: `floorlamp`, `lavalamp` (model and footprint); `stringlights` and `neonheart` are only names in the old catalogue, with no model | | `Resources/Shop`, `decor-catalog.ts`, `ShopCatalog.swift` |
| A shared three-way light (`on`, `cosy`, `off`) | written, used only by the dev demo room | `RoomLight.swift`, `PairPlay.roomLight` |
| The cat's brain reads the hour, the window, the weather and sunbeams | in use, but **the weather is always `.clear`** because `CatDirector` never passes the window's weather | `CatUtility.timeTerm`, `roomTerm`, `CatDirector.swift` |
| What the cat watches out of the window (`ViewRecipes.interest(at:)`) | written, no caller | `ViewRecipe.swift` |
| The cat's day follows the **pair's** clock (the adopting phone's UTC offset, kept on the server); the room's light follows **each phone's** clock | shipped, and the two can disagree | `CatLife.context.utcOffset`, `Daylight.localHour()` |
| Events about any of this | none. `RoomCustomised` is in the contract and never sent | `metrics.ts`, `ReportEventsRequest.swift` |

`docs/release-flags.md` says the app reads all four owner flags. For `window-view` and
`room-lighting` that is not true today; fix the line when this work starts.

### What the numbers say (production, 2026-12-22)

- 93% of active pairs care for the cat and decorate in a month, 68% in a week. The room is where
  pairs already spend their time, so atmosphere belongs in the room, not in a new screen.
- 34% bought a Shop piece in 30 days, from a catalogue of 18 (12 pieces, 6 inks). The catalogue is
  thin and the coins are being spent: a pair will buy new things for the room.
- The median balance is 62 coins, about five days of full play. A light piece priced 60 to 150 is
  in reach in days. One priced at 300 is not, and should not be a light.

## 1. What is free and alive

**Proposal: the sky, the hour, the season, the weather and the cat's response to them are free,
the same for every pair, and never sold.** They are what makes the room a place and not a picture,
and they give the reason to open the app that the gameplay docs keep looking for: it is raining in
the room now, and it was not this morning.

Two lessons from comparable games, taken as principles, not copied:

- **The real clock is the game's calendar.** Animal Crossing ties days and seasons to the real
  clock, and its makers say the game is best played without jumping ahead
  ([GamesRadar](https://www.gamesradar.com/animal-crossing-new-horizons-developers-think-playing-without-time-travels-best-in-the-long-run/)).
  New Horizons was the first in the series with a southern hemisphere, so the seasons match where
  the player lives
  ([Nintendo Life](https://www.nintendolife.com/news/2019/06/animal_crossing_new_horizons_caters_for_players_in_the_southern_hemisphere_finally)).
  Usagi Shima calls its real-time day and night "a creative way to introduce elements from real
  life" ([devlog](https://usagishima.net/2021/04/13/devlog-2-real-time-day-night-cycle/)).
- **A world that changes by itself is checked on; a world you change by paying is decorated.**
  [gameplay-home.md](gameplay-home.md) (Tsuki, Usagi Shima, "nothing bad ever happens in Hay
  Day") makes the same point about the cat. Atmosphere is the cheapest way to give the room the
  same quality.

### Time of day: each partner's own clock

**Proposal: the light in the room follows the phone's own clock, as it does today.** The cat's day
keeps following the pair's clock, as it does today.

- Light is about where *you* sit. Opening the app in bed at night and finding a lit noon room
  breaks the feeling more than anything else here. Each partner sees the room in their own hour.
- The cat's sleep and habits need one clock, or the two phones would tell different days (the
  brain is replayed on both and must agree; [cat-brain.md](cat-brain.md#determinism-and-sync)).
  The pair clock is the adopting phone's offset, already on the server.
- **Sunrise and sunset follow the date** (Proposal), from a fixed latitude of about 50° and the
  hemisphere below. Today they are 6.3 and 19.3 all year. Long summer evenings and a dark 16:30 in
  December are the cheapest real change in this document: one function in `Daylight`, no art.

**Partners in different cities.** Most pairs share a time zone, and nothing changes for them. For
a pair in different zones, the room is still one home seen at two hours, like two people calling
each other across the world:

- the cat may be asleep in a lit afternoon room. Cats nap all afternoon, so this reads as true;
- **Proposal: a small clock on the bedroom wall shows the partner's time when they are three or
  more hours apart**, and the cat's "watch your partner's window" step (it already exists, as a
  slow blink) happens at the partner's dusk. This needs no art beyond a clock face. It needs the
  partner's UTC offset on this phone, which is a privacy question ([Open
  questions](#open-questions-for-the-owner)): an offset is close to a location.
- Not proposed: showing the partner's sky in the window (`theirSky`, retired). It splits one window
  in two and makes the home feel like two places.

### Season: from the date, in the right hemisphere

**Proposal: the season follows the calendar** (winter December to February in the north, June to
August in the south). The hemisphere comes from the phone's region setting
(`Locale.current.region`), read on the phone, never sent, with no permission. It is a guess, not a
location. A pair in two hemispheres sees two seasons, which is rare and harmless.

What a season changes, free, all from art that exists or is drawn in code:

| Season | Outside | Inside | The cat |
| --- | --- | --- | --- |
| Winter | short days; snow often, frost on the glass; the December street in the snowy view | lamps come on earlier; snow on the roof beams only now | loafs more, seeks the lamp's warm pool and the rug |
| Spring | longer evenings; rain showers; birds in the views that have them | | chatters at birds |
| Summer | long light; clear most days; warm dusk | the low sun reaches further across the floor | sprawls on the cool floor, naps in the afternoon |
| Autumn | rain and fog; leaves in the views with trees | | watches leaves fall |

Seasonal **decorations** are separate and are things, so they can be sold
([section 2](#2-what-may-be-sold-and-what-never)). The season is never a deadline. Whatever a
season brings comes round again next year.

### Weather: the home's own climate, not the user's

**Proposal: the weather is a pure function of the pair, the home and the date-hour.** It is not
real weather.

- Real local weather needs a location, and [privacy.md](privacy.md) promises no location, while
  [gameplay-home.md](gameplay-home.md#8-what-not-to-build) rules out features that need a new
  permission. It would also show two different weathers in one home.
- Each home has a **climate**: a chance of rain, snow and fog for each season. The suburb is
  temperate. The snowy view snows most of the winter. The desert almost never rains. The weather
  is then drawn from a seeded random walk over the hours, using the pair's seed, the home and the
  date. Spells last several hours, and nothing flickers. Both phones compute the same weather,
  with no server and no network, just as the cat's day is computed today.
- It is believable rather than true: "it's raining at home" means *your* home, the one with the cat.
- The cat brain gets the same weather. The one-line gap in `CatDirector` closes in the same change.
- Rare weather is earned by waiting, never sold: a thunderstorm (the rainy suburb already has
  lightning), the first snow of the year, a clear night with shooting stars. Nothing announces it
  and no push is sent.

### The living room

The living room has no view, only a glow. **Proposal: leave it as it is for now.** Its window is
part of a baked diorama, so giving it a view is Room work. The bedroom is where atmosphere is
shown. The living room's light does follow the hour, cheaply: the same `Daylight` tint on its
fixed lights, so that both rooms agree it is evening.

## 2. What may be sold, and what never

The rule that decides every case: **if it would be bought in a real home, it may be sold. If it is
the world outside, or a setting, it may not.** Light, weather and season are the world. A lamp is
a thing.

### Never sold, for coins or Plus

- The time of day, the season, the sky, sunsets, stars.
- The weather, or any weather on demand ("make it snow"), or a better chance of rare weather.
- A view as a Shop card, a bundle or a parcel choice. The owner's concern is right: a view bought
  from a grid of cards is wallpaper, and once it is wallpaper the window is no longer a window. A
  view changes only by moving ([section 3](#3-moving-house-plus)).
- A "lighting" as a filter over the whole room (colour grading, a neon cast). Light in a room
  comes from something in it. The six `RoomLighting` looks should not ship as a picker. Each one
  becomes the thing that would make that light (below).
- How the cat responds to any of it. No reaction needs a purchase: the warm pool works with the
  starter lamp every pair owns.
- Anything random, anything gone after a date, any "last chance".

### Sold for coins: things that make light, and things at the window

| What | Light it gives | Model | Price (Proposal) | The `RoomLighting` it replaces |
| --- | --- | --- | --- | --- |
| Mushroom Lamp (sold today) | a warm pool on the floor, switched with the room's lamps | exists | 140, unchanged | `amber-lantern` |
| Paper Lantern (sold today) | a soft globe by the window | exists | 150, unchanged | `amber-lantern` |
| Fairy lights | a string of warm points along a wall or the sill; the cat bats the low end | new (only a name today) | 90 | `fairy-lights` |
| Floor lamp | a tall warm cone; a reading corner | `floorlamp`, bundled | 180 | |
| Candle jar | a flickering low light, glass jar, no open flame near a cat | new, small | 60 | `candle` |
| Lava lamp | a slow coloured glow | `lavalamp`, bundled | 120 | `neon-night`, toned down |
| Sheer curtains | soften and warm the daylight; a breeze in summer | new | 90 to 150, three colours | `golden-hour` stays the real dusk, free |
| The window seat | a place in the light; the cat's favourite | bundled | 260 | |

- **The two light pieces sold today do not light.** The Paper Lantern's copy says it "hums with
  light". The first lit-piece change fixes what pairs already paid for, before anything new is sold.
- A lit piece follows the room's switch and the dark: it is on in the evening, off by day, and
  off when the lamp switch is off. Nothing has a separate control.
- Prices follow [economy.md](economy.md#the-pricing-anchor). Light pieces are first and mid
  pieces, 60 to 260. Most are in reach of the median balance within a week, which makes them the
  sink the thin catalogue lacks.
- A neon heart (a name in the old catalogue) is left out. Pink and purple neon is the look the
  design rules warn against (`design-taste`), and nothing in the room is that colour.

### Seasonal decorations, for coins, returning every year

Taken from [gameplay-home.md](gameplay-home.md#7-seasons-and-the-long-run) (mechanic 22). A box of
decorations comes out of the closet in December and goes back in January. It comes out again the
next year with everything the pair added. The box and a first string of lights are free. Further
pieces (a wreath, a paper star, a pumpkin, a spring branch in a jar) are coins, are sold every
year in their season, and the Shop says "back every winter". This replaces economy.md's
"seasonal items that leave the catalogue" for these pieces: a season is not a deadline.

### Plus

Plus holds one thing in this document: **moving house**, below. It does not hold the weather, a
season, the sky, a better light or the lit pieces. The lit pieces are ordinary Shop pieces, so a
parcel may bring any of them, as it brings any piece up to 320.

## 3. Moving house (Plus)

The owner likes moving house as a Plus feature, at most once a week. This section designs it.
It is the only way a pair's window changes.

### What a move is

A move is a **new home**: a new view out of the window and that place's own climate. Everything the
pair owns comes along and stands where it stood. The cat goes through the first day in the new
place.

- **A home is a view plus its climate.** The 15 views become 15 homes, each with a name, a line and
  a climate (Suburbia: temperate; Snowy December: long snowy winters; the desert: dry and starry).
  The room's shape stays the same in the first version, and the listings sheet says so plainly:
  "Same room, new street." A different room shell per home is a scene's worth of art per home
  ([gameplay-home.md](gameplay-home.md) mechanic 25); not proposed.
- **The hour and season still apply.** A home's built-in hour (the dusk of the pink-dusk view, the
  night of the desert) becomes only how its listing is pictured. In the room every home follows the
  real clock like Suburbia does. Each recipe takes an hour already, but not every recipe looks right
  at every hour: an art check per home before it is listed.
- **Move day.** The furniture is packed: each piece stands in a box on its own cells for the first
  visit after the move. A tap on a box unpacks it, and either partner can unpack. The window
  already shows the new street. Boxes are the `box` model, which is bundled.
- **The cat on move day.** She goes into the first box (the brain has the box affordance), then
  goes round the room: every piece counts as "placed today", so Explore is about twice as likely for
  a day, and she inspects each one ([cat-brain.md](cat-brain.md#choosing-an-activity)). The window
  comes first: a long Watch at the new street. She is curious, never scared or sad
  ([cat-brain.md](cat-brain.md#rules-that-stay)).
- **The homes you lived in are kept.** A line in the home book ("Rainy suburb, from 3 January to 9
  February") and the listing picture. Moving back to an earlier home is a move like any other.

### Both partners agree

- One partner opens the listings and **proposes** a home. The other sees the proposal in the room:
  a leaflet on the table with the listing's picture, and one Inbox line ("Mia found a place by the
  lake"). No push beyond the Inbox's usual one.
- The other **accepts** or **says not this one**. Nothing happens until both have said yes. A
  proposal **never expires**. The proposer can take it back, and a new proposal replaces the old
  one.
- Why both: the home is the pair's. One partner moving the window under the other is the "the app
  turned my wife into my manager" problem
  ([gameplay-home.md](gameplay-home.md#2-what-the-references-teach), lesson 7) applied to the room.
  It also makes the move a small shared decision, which is the kind of thing Ourio is for.
- **A pair of one cannot move.** After a partner leaves, the home stays as it is.
- Server: one row per pair (`home`, `moved_at`, `proposal {home, by, at}`) in the pair's
  `PairRoom`, the same last-write rules as the layout. The home reaches the Room through
  `RoomInput` as one new field. No scene type leaves the Room (AGENTS.md, the Room is sealed).

### At most one move a week, and why

**Proposal: a move is possible after seven nights in the current home.** This is the owner's "at
most one a week", phrased as living somewhere.

- **A home has to be lived in to be a home.** A view changed daily is a wallpaper switcher, and a
  wallpaper switcher is exactly the Shop card the owner does not want.
- **The cat's welcome only means something if it is rare.** Her exploring day is the event; weekly
  at most keeps it one.
- **Content lasts.** 15 homes at one a week is about four months before a pair has seen them all,
  and most pairs will stay in a home they like far longer.
- **It is not a timer to skip.** No coins, parcel or purchase moves a pair sooner, ever. The sheet
  shows a date ("You can move again from Sunday"), not a countdown, and no push says the week is up.
  A proposal can be made any time, and it is accepted and carried out once the week is up.

### When Plus ends

- The pair **keeps the home it lives in**, for good, with its climate and everything in it.
- A move already accepted is carried out. A proposal not yet accepted stays on the table and waits
  for Plus to come back ("Moving needs Plus"). It is never thrown away.
- The home book, the listings seen and the past homes stay.
- New moves stop. That is the only change.

This keeps the promise of [subscription.md](subscription.md#recommendation): "every piece chosen …
stays". Nothing a pair has is taken away when they stop paying.

### The free pair

- **Every pair starts in Suburbia**, the home every build shows today. Onboarding does not change.
- **Proposal: one free move, ever, for every pair**, offered once when the pair reaches its first
  month together in the room (30 days after pairing), as a leaflet the cat brings to the table.
  My reasons:
  - **A free pair knows what Plus is.** A move is an experience, not a feature on a list: the boxes,
    the cat in the box, the new street at night. Once a pair has had one, the Plus sheet sells a
    pleasure it knows, not a description.
  - **It keeps the window honest.** Without it, every free pair's window is the same street forever,
    and the one thing in the room that can change never does unless you pay.
  - **It costs nothing.** The code is the same as a Plus move, and the limit is one row on the
    server.
  - **Against it:** it uses up one of 15 homes for a pair that may later subscribe. That is small.
    It is also one more place that leads to Plus. The leaflet never mentions Plus. Only the
    listings sheet does, after the free move is spent, in one line.
- A free pair that has used its move can still look at the listings. That is the Plus entry point
  for moving, and the only one.

### How it fits the parcel and the rest of Plus

- [subscription.md](subscription.md#recommendation) says Plus gives a parcel a month "and nothing
  else in the app is locked". [plus-pair.md](plus-pair.md) already changed that (question packs,
  the reading). Moving would be the second Plus-only ability. **If the owner accepts it, the
  recommendation's line changes** to say what Plus holds: parcels, room space, the reading and
  packs, and moving house.
- A move is not a parcel and does not use one. Parcels are things kept. A move is the right to
  change homes, and the homes are kept. Both leave something behind, which is the spirit of Plus v2.
- On move day, an unopened parcel waits at the new door, so a pair with Plus sees both in one visit.
  This is a small touch, not a rule.
- The 13 to 17 rules of Plus apply unchanged (`plus-teens`). Nothing in moving needs text.

### Apple

- **3.1.2(a), ongoing value.** An auto-renewable subscription has to give ongoing value. A move a
  week over a set of homes is a repeated use, not a one-time unlock. The weekly limit helps: a pair
  that pays for a year gets something in every week of it. New homes, added as they are drawn,
  are the kind of regular, substantive update 3.1.2(a) gives as an example. No schedule is promised.
- **3.1.2(a), nothing taken away.** No pair loses anything it has when Plus is added or ends:
  views were never released, and the current home is kept on cancel.
- **3.1.2(c), clear before purchase.** The Plus sheet says "Move house once a week: 15 homes" (the
  number on the day it ships), next to the parcel. It never lists homes not in the build (2.3.1,
  2.5.19: every home in the build is complete and reviewable).
- **3.1.1.** Plus is sold through In-App Purchase, as today. The one-purchase-two-accounts
  question in subscription.md is unchanged by this.
- These readings are mine, from the guideline text as it is commonly quoted. Check them against
  the current text before submission, as experiments.md asks.

## 4. How the cat responds to the atmosphere

The cat is the core of the app, so atmosphere should be felt mostly through her. A change outside
that she ignores is a background. One she reacts to is an event in the room.

What the brain already does and the room does not feed it:

| Already in the brain | Today | Proposal |
| --- | --- | --- |
| Watch ×1.6 in rain or snow, ×1.1 in fog | always clear | feed the window's weather (one line in `CatDirector`) |
| Sunbeam: Rest ×1.25 under the window, 09:00 to 17:00, clear weather | clear all day, so always on by day | real weather, and the season's sun |
| Play and mischief peak at dawn and dusk; rest after midday; deep sleep 22:00 to 06:00 | in use | unchanged |
| A piece placed in the last day: Explore ×2.2, inspect it | in use | used by move day |
| What there is to watch out of the window (`ViewRecipes.interest`) | no caller | her gaze follows what moves in the view: a car, a walker, the roof cat, a bird |

New, each a weight or a short script on clips she has or the clips list already wants:

| Atmosphere | What she does | Clip |
| --- | --- | --- |
| Rain | sits at the glass and paws at a drop running down it (the view already draws a big drop "for the cat to paw at"); naps longer | bat, sit, loaf |
| Thunder (rare, rainy views) | a startle, then she comes to you, and a pet settles her. The only moment a touch comforts her. Never fear that lasts | startle (wanted), seekYou |
| Snow | watches flakes, head up; chatters | lookUp (wanted), chatter |
| Fog | loafs on the sill | loaf |
| Night, lamp on | lies in the lamp's warm pool: the sunbeam's night twin, from any lit piece, the starter lamp included | loaf, curl |
| Night, lamp switched off | sleep comes sooner | |
| Fairy lights low on a wall | bats the low end | bat |
| Winter | Rest and warm spots score higher | |
| Summer afternoon | sprawls on the floor | sleep |
| Move day | into a box, then round the room, window first | sit, sniff |
| The partner's dusk, pairs apart | the slow blink at the window | slowBlink |

Rules held: she is never cold, wet, scared or unhappy because of the weather; she is never
"lonely" because a light is off. Every reaction is something to watch, and none is something to fix.

## 5. Cost and order

| Piece | State | Work | Art |
| --- | --- | --- | --- |
| 15 views | drawn, finished | sync, and an art check of each at every hour and weather | small fixes |
| Weather drawing | drawn for every view (rain, snow, fog, glass) | a source: the climate function | none |
| Day and night in the bedroom | shipped | sunrise and sunset by date; the living room's tint | none |
| The cat's terms for weather and window | written | feed them | none |
| The six lightings | names only | do not build them as filters; replace them with pieces | per piece |
| Lit pieces | none: a placed piece cannot carry a light | Room work in `DecorStage`, and a budget (at most three lit pieces, measured on an iPhone 12) | light rigs on the lamp, lantern, floor lamp and lava lamp; fairy lights and a candle jar are new models |
| Moving house | none | server state, the listings sheet, move day, Plus gating | listing pictures (rendered from the recipes, as the screenshots here were) |
| Seasonal box | none | the box, the yearly return | pieces per season |

### First slices, in order

1. **Weather and season (`room-weather`), free, about 2 weeks, no art.** A pure climate function
   in `packages/ios/pet` (Foundation only, so it is tested on the pc too), with the Suburbia
   climate. Sunrise and sunset by date and hemisphere. The window's weather goes to the room and
   to the brain. Snow on the beams only in winter. The cat's rain and snow reactions from existing
   clips. Behind an experiment, below. It is the cheapest test of the hypothesis that a changing
   world brings people back.
2. **Lit pieces, about 3 weeks.** A placed piece can carry a light. The Mushroom Lamp and the Paper
   Lantern light up (a fix). Fairy lights and the floor lamp join the Shop. The cat's warm pool.
   Remove `RoomLighting` and the `room-lighting` key's variants from the registry's plans (keep the
   key retired, as experiments.md asks).
3. **Moving house, about 4 weeks.** Homes with climates (the art check of all 15 first, perhaps
   10 homes at launch), the pair's home on the server, proposals, move day, the free move, Plus
   gating, the Plus sheet's line. Needs `plus` on, so it follows Plus release 1.
4. **The seasonal box, about 2 weeks plus art**, timed to have its first season ready
   (autumn or winter 2027).

Not before slice 3: the `window-view` flag. Today it would assign a view to a pair, which is
the "view as a setting" this doc rules out. Leave it in `draft` and retire it when moving ships.

## 6. How to measure it

### Events

Existing and useful: `AppOpened`, `SessionEnded` (with its ranges), `RoomOpened` (`room` or
`city`), `DecoratingOpened`, `RoomItemPlaced`, `ShopItemViewed`, `ShopItemBought`, `PaywallShown`,
`PurchaseStarted`, `PurchaseCompleted`. Every event's Analytics Engine row and Basin row carry the
pair's variants, so any of them splits by experiment.

New, each a privacy decision (analytics.md, privacy.md, `clientEventRules`):

| Event | Detail | Why |
| --- | --- | --- |
| `RoomCustomised` (exists, never sent) | `home-<id>` on a move | moves, by home |
| `HomeMoveProposed` | the home's id | proposals against moves: do partners agree? |
| `HomeMoveAnswered` | `accepted` or `declined` | |
| `RoomLightSwitched` | `on` or `off` | is the lamp a thing people touch? |
| `PaywallShown` | new place `moving` | the moving entry point |

Not proposed: an event per weather or per minute watched. The weather is computed and can be worked
out again from the pair and the date if a question needs it.

### Experiment: `room-weather`

Following [experiments.md](experiments.md#adding-an-experiment):

- **Kind** `experiment`. **Variants** `off` (the default and control: today's clear Suburbia, fixed
  sunrise) and `on` (slice 1). Weights 1:1. `pairedSince` set at the start, so only new pairs enter
  and no pair's sky changes under it.
- **Primary metric**: the share of days 8 to 28 on which **both** partners opened the app. This is
  the hypothesis ("a reason to open") and is close to the north star.
- **Secondary**: the share of sessions of three minutes or more; `RoomOpened` `city` against `room`
  (does the bedroom, which has the window, gain?).
- **Guardrails**: notes per pair per day; `SessionEnded` `under-1m` share (a heavier scene should
  not make the app feel slow); crash-free sessions.
- **Size**: day-28 both-active is a rate near 30 to 60%. At 200 pairs an arm only a gap of about
  13 points shows. Atmosphere is a mild effect, so expect a null and read it with the real-couple
  beta and conversations. If `on` is not worse on any guardrail, ship it anyway: it is free, makes
  the room truer, and the cat's reactions need it. That decision is written here before the test.
- **App Store**: both variants are complete in the build, and the variants are described in the
  review notes.

### Lit pieces: no experiment

They are Shop pieces. Read: `ShopItemViewed` to `ShopItemBought` for light pieces against the
rest; the share of buying pairs whose first piece in 30 days is a light; `RoomLightSwitched` per
active pair-week. The economy report's balances should fall after they ship (a working sink).

### Moving house

Plus pairs will be few, so read within the arm, not between arms:

- share of Plus pairs that move in their first 30 days; moves per Plus pair-month;
- proposals accepted against declined, and the median days from proposal to answer;
- `SessionEnded` from three minutes and up, the three days after a move against the three before
  (the novelty lift);
- Plus renewal and cancel rate, pairs that moved against pairs that did not;
- free move: the share of eligible pairs that use it, and `PurchaseStarted` within 14 days after it
  against eligible pairs that did not move. This is observational, so it shows a direction, not a
  cause.
- **Works if** half of Plus pairs move in their first month and acceptances outnumber declines 3
  to 1. **Rethink if** under a fifth move, or declines are as common as acceptances: then a move
  feels like one partner's whim, and the agreement step needs another look. Starting thresholds by
  judgment, to move once there is a baseline.

## Open questions for the owner

1. **Weather is the home's, not real.** Accept a seeded climate per home over real local
   weather (which needs a location and a privacy change)?
2. **Light follows each partner's clock, the cat follows the pair's.** Accept, knowing a pair in two
   time zones sees a napping cat in one partner's afternoon?
3. **The partner's clock on the wall** for pairs three or more hours apart needs the partner's UTC
   offset on this phone. Is an offset acceptable under privacy.md, or leave it out?
4. **Hemisphere from the phone's region setting**: good enough, or northern seasons for everyone?
5. **No lighting filters.** Drop the six `RoomLighting` looks as a picker and sell only the pieces
   that make light?
6. **One free move for every pair**, at the first month: yes, or Plus only from the start?
7. **"After seven nights in a home"** as the form of the weekly limit, rather than a calendar week?
8. **Both partners must agree** to every move, with no way round it for a pair whose partner is
   quiet. Accept that a proposal can wait forever?
9. **Same room, new street.** Is a move that changes only the view and climate enough to be called
   moving house, or should it wait for a second room shell?
10. **Subscription.md's line** "nothing else in the app is locked" changes if moving is Plus. Accept
    the change?
11. **Seasonal pieces return every year** rather than leaving the catalogue, replacing that line of
    economy.md for them?
12. **First slice as an experiment** with the decision written in advance: ship `on` unless a
    guardrail gets worse, even if the primary metric shows nothing?

## Evidence

- Code read on `main` at `8ed53953`: `apps/ios/WindowViews`, `apps/ios/Nooki/Scene`
  (`WindowPicture`, `CityRoomScene`, `CityWindowView`, `Daylight`, `DioramaScene`, `CatDirector`,
  `RoomPieces`, `DecorStage`), `apps/ios/Nooki/Room/RoomHost.swift`,
  `apps/ios/Nooki/UI/Settings/LabsSections.swift`, `packages/ios/pet` (`WindowView`, `RoomLighting`,
  `RoomLight`, `Brain/CatUtility`, `Brain/CatBrain+Choosing`), `packages/ios/features`
  (`RoomInterface`, `WidgetBridge/RemoteFlags`, `WidgetFeatures`),
  `packages/backend/flags/src/experiments.ts`, `packages/contracts/domain/src/metrics.ts`,
  `shop.ts`.
- Docs read: gameplay-home, gameplay-vision, city-room-style, experiments, economy, subscription,
  plus-pair, cat-brain, design-system, analytics.
- Production numbers: `pnpm admin`, 2026-12-22, as given in the task.
- Games, for principles only: Animal Crossing's real-time clock and hemispheres
  ([GamesRadar](https://www.gamesradar.com/animal-crossing-new-horizons-developers-think-playing-without-time-travels-best-in-the-long-run/),
  [Nintendo Life](https://www.nintendolife.com/news/2019/06/animal_crossing_new_horizons_caters_for_players_in_the_southern_hemisphere_finally));
  Usagi Shima's real-time day and night
  ([devlog](https://usagishima.net/2021/04/13/devlog-2-real-time-day-night-cycle/)); Neko Atsume's
  calendar seasons by hemisphere (a fan thread, not official, not relied on). Nothing was found on
  weather or seasons in Widgetable's or Twogether's own pages
  ([Widgetable](https://apps.apple.com/app/id1641107226)); their pets and paid wardrobes are in
  [plus-pair.md](plus-pair.md#what-others-do).
- Apple guideline readings (3.1.1, 3.1.2(a), 3.1.2(c), 2.3.1, 2.5.19) are from the commonly quoted
  text and were not checked against the current page for this doc.
