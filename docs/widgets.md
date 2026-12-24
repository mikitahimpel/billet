# Widgets

The widget extension is `apps/ios/OurioWidgets`. Every widget is one idea on warm paper (`Ink.screen`), with
honey spent once; text is the `.ourio*` styles, never smaller than `.ourioMicro`, and a widget caps Dynamic Type at
`xLarge` (`widgetTypeCap`).

| Kind | Families | Shows |
| --- | --- | --- |
| `com.ourio.app.cat` | small, medium, large | Mochi on her floor and how she is (`MochiPose`), Lv chip, Pet and Hug buttons |
| `com.ourio.app.us` | small, medium, large | days together, the next date, the streak (`StreakGlance`) |
| `com.ourio.app.partner` | small, medium | the partner's newest drawing or check-in on a stamped card (`PartnerNews`) |
| `com.ourio.app.coins` | small, medium | the balance and Mochi's care level (`CoinsGlance`) |
| `com.ourio.app.memory` | small, medium, large | the pinned moment as a print |
| `com.ourio.app.day` | large | Mochi, days together and the partner |
| `com.ourio.app.block` | small, medium | one configurable block: mood, list, date idea, moment |
| `com.ourio.app.lock.{us,streak,cat,partner}` | circular, rectangular, inline | the same facts for the Lock Screen |
| `com.ourio.app.drawing` | small, medium, large, rectangular | the partner's latest drawing |

Controls: `com.ourio.app.pet` (Pet Your Cat) and `com.ourio.app.hug` (Send a Hug, a Missing-you check-in).

## What a widget reads

`FamilyProvider` builds one `FamilyEntry` per entry date: the `OurioSnapshot`, `WidgetFacts` (streak, wallet and
latest drawing from the App Group) and, for the Memory widget only, the pinned photo downsampled to 600 px. All
mapping from state to words is pure and tested in `FamilyLogicTests`; the views only lay it out. Mochi's pose comes
from facts the extension has: a purr, the night, a fresh drawing or check-in. Her needs (hungry, tired) live in the
app and are not in the App Group, so no widget shows them yet.

Her figure is `CatFigure`: the seated hero the app bakes for its splash (`Nooki/Resources/Hero/Hero-<coat>.webp`,
`Tools/bake_hero.py`), in the coat the snapshot's `catAvatar` names, read once per coat and downsampled to 720 px,
standing on a honey glow with a contact shadow under her paws. The extension bundles the six rest images and none of
the blink or ear patches (`project.yml`); `CatFigureTests` checks every coat is there.

## Timelines

`FamilyTimeline.entryDates` lists the moments the picture changes by itself (a purr ends, news goes stale, night
and day, midnight) and keeps entries at least ten minutes apart; the timeline policy is `.atEnd`. Saves elsewhere
reload through `WidgetCenter`: the app on backgrounding, and `LatestDrawing.widgetKinds` when a drawing arrives.

## Looking at them

`WidgetGalleryTests` renders every widget for a Pro Max and an SE, light, dark and accented, into
`$BILLET_SAMPLES/widgets` (CI keeps them as the `samples` artifact); it renders without WidgetKit, so the system
tint is not drawn. Settings, Widget gallery draws the widgets live: `FamilyViews.swift`, `LockViews.swift` and
`WidgetFacts.swift` are compiled into the app as well as the extension, and `WidgetStage` / `LockScreenStage` in the
design package put each view at its true size on a wallpaper. A view that needs WidgetKit to draw (the system gauge)
checks `drawsGaugesItself`, which the gallery sets, and draws the ring or bar by hand.

## Getting a widget on screen

On 2026-12-22, 403 of 825 onboarding answers (49%) picked the goal "Use widgets", but 25 of 1003 people (2.5%) added a
widget the day they onboarded, and 10% of pairs had one within 7 days of pairing (median about 2.6 hours after
pairing). Only 10% of those who add one remove it. iOS gives an app no way to add a widget, so the product is the
moment we ask and a clear how-to of the system's own gestures.

### The offers

Two offers, each at most once on a phone, at most one per open of the app, and only on the World tab of a paired
Home (the unpaired Home has its own card). An offer is a card among Home's cards, with a close and "Show me how"; the
how-to opens only from that button, never by itself.

| Offer | Tip id | When | Shows |
| --- | --- | --- | --- |
| The partner's news | `widget-partner` | Their newest drawing or note on this phone is under 48 hours old and no widget that shows their news (Drawing, Note, From your partner, Your partner on the Lock Screen) is placed | "Put Ilya's drawings on your Lock Screen", then their real drawing or note in the Lock Screen's rectangle under the clock, and the five Lock Screen gestures |
| The goal | `widget-goal` | Onboarding's goals included `widgets`, no widget at all is placed, it is the account's second calendar day or later, and no widget offer was shown before | The cat asks, in the first person: "Room for me on your Home Screen?", then the Mochi widget on a Home Screen and the four Home Screen gestures |

The partner's news comes first: it is the moment the widget has something of theirs to show. Either offer stands for
the goal's, so someone who saw the first never gets the second.

`WidgetOfferMoment` (`packages/ios/features/Sources/WidgetOffersInterface`) holds the rules and `WidgetOfferMachine`
the card's states (`watching`, `offering`, `explaining`, `rested`); both are tested on Linux. `WidgetOffersPresenting`
in the app asks once Home has settled after coming to the front (three seconds, and nothing presented over it), with
the kinds WidgetKit reports, the partner's news from `LatestDrawing` and the notes, the onboarding goals and the day it
began. The card and the how-to are `WidgetOfferCard` and `WidgetHowToSheet` in `FeatureWidgetOffers`; the preview is
`PartnerNewsLockPreview` (a one-widget `LockScreenStage`) or the gallery's own Mochi widget.

### One offer per open

`HomeOfferSlot` is Home's one offer per open of the app, freed when the app goes to the background. A widget offer
is made only while no other offer holds it and no Plus card is up, and claims it when its card shows. The notification
primer (`partner-return`) asks for the same moment, the partner doing something for you: it claims the slot with
`claim(.notifications)` before it offers, so when the primer is due, the widget offer waits for the next open. Of two
due in one open the primer usually wins, as the widget offer waits three seconds for Home to settle.

### Drawing on the partner's Lock Screen

The canvas says under the partner's name where the drawing lands (`DrawingReach`): "Lands on Ilya's Lock Screen" when
their phone has the Drawing widget, "Ilya sees it in the app: no Lock Screen widget yet" when it doesn't, and "Shows on
Ilya's Lock Screen if they have the widget" when the server hasn't said. The + menu's entry is "Draw on Ilya's Lock
Screen" once there is a partner.

The yes or no is `partnerHasDrawingWidget` in `GET /v1/pair`: whether the partner holds a `widget` push token, which
their phone already registers for the Drawing widget's pushes. Each time the app comes to the front it compares
WidgetKit's kinds with the token: with a Drawing widget placed it registers the token, and once none is placed it takes
it back (`DELETE /v1/devices/current/push-token/widget`, `WidgetTokenStep`). No new data about the partner is kept or
shown: the token was already on the server, and the answer is only whether it is there. A phone on an older build
never takes its token back, so it can read "yes" after its widget is gone, until it updates.

### Measuring it

- `WidgetKindAdded` and `WidgetKindRemoved` carry the kind (`cat`, `lock-partner`, `drawing`, … or `other`), next to
  `WidgetAdded` and `WidgetRemoved` with the family. The first look after the update counts every kind already placed.
- The offers report `TipShown`, `TipAction` ("Show me how") and `TipDismissed` (the card's close) with their tip id.
  A card the person leaves without touching counts as shown only.
- Whether an offer led to a widget: a `WidgetKindAdded` from the same person within 24 hours of the `TipShown`, read
  in Basin by `analytics_id`; the kind tells a Lock Screen widget (`drawing`, `note`, `lock-*`) from a Home Screen one.

### Proposed experiment: `widget-moment`

Not built yet; this is the proposal.

- **Question:** does offering the widget when the partner's first news arrives get more pairs to place one than the
  onboarding page alone?
- **Unit and targeting:** the pair, new pairs only (`pairedSince` at the start), app versions with the offers.
- **Variants:** `onboarding` (the onboarding widget page only: no `widget-partner` offer; the goal offer stays in both
  arms, so the arms differ in one thing) and `moment` (the offer as above). Weights 1:1, exposure 100%.
- **Primary metric:** the share of pairs where at least one partner has a widget that shows the partner's news
  (`WidgetKindAdded` with `drawing`, `note`, `partner` or `lock-partner`) within 7 days of pairing.
- **Secondary:** any widget within 7 days; time from pairing to the first widget; `WidgetButtonTapped` per pair with a
  widget; drawings sent per pair in days 1 to 7 (`NoteSent`); the offer's shown to acted rate.
- **Guardrails:** `WidgetKindRemoved` within 7 days of an add (today about 10%), day-7 retention, `TipDismissed`
  rate, the notification primer's opt-in rate (they share the moment).
- **Size:** today about 10% of pairs place a widget in 7 days. To see that rise to 15% at a two-sided 5% level with
  80% power takes about 700 pairs per arm; at the current pairing rate that is several weeks, so read it once, at the
  planned size, not as it runs.
- **Build:** add `widget-moment` to `Experiments` and the registry. In `onboarding`, the machine runs the same and
  draws nothing, and reports `TipShown` as `widget-partner-hold` where the card would have been, as the `hints`
  holdout does, so both arms are measured from the same moment.
