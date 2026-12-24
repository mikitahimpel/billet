# Bringing the second partner back

In production (2026-12-22) both partners were active on day 7 in 20% of pairs and at least one in
about 33%, so one partner is often alone in the room. Only 22% of active pairs received a push in
30 days. Two things answer that: the cat nudges the partner who stays away, and the app asks for
notifications when they are worth something.

## Pushes today

Every push names a thread; the app counts it under that kind as `PushReceived` and `PushOpened`
([analytics.md](analytics.md)).

| Thread | Sent when | Lane | Counted on arrival |
| --- | --- | --- | --- |
| `notes` | The partner sends a drawing, photo or text | Alert, widget, Live Activity (room ledger) | yes |
| `reactions` | The partner reacts to your photo | Alert (room ledger) | yes |
| `streak` | The partner did their part today, or the day lit | Alert (room ledger) | yes |
| `who-knows-who` | The partner finished their side of a round | Alert (room ledger) | no |
| `draw-guess` | A riddle for you, or how yours ended | Alert (room ledger) | no |
| `pick-tonight` | You both want the same title | Alert (room ledger) | no |
| module threads (`tier-lists`…) | A module's "your turn" (`PartnerPush`) | Alert, one try | no |
| `cat-nudge` | The cat nudges the partner who stays away (below) | Alert (room ledger) | yes |

"Counted on arrival" is whether the push sets `mutable-content`: only then does the notification
extension run and note it. Opening is counted for every thread. The streak's 20:00 reminder and the
reminders to invite the partner (`InviteReminder`, opened as `invite`) are local notifications the
phone plans itself, not pushes.

## When the app asks for notifications

The system dialog only ever follows a tap:

- **Onboarding:** the notifications primer, after its button ([onboarding.md](onboarding.md)).
- **After the first send** of a drawing or riddle: the reason is plain, the partner's answer comes
  as a notification.
- **Settings > Delivery:** "Turn on", which opens the system's Settings once the dialog was answered.
- **When the partner has just done something for you** (a note or drawing arrived, or they cared
  for the cat) and this phone has not been asked yet: a quiet card on Home offers it. It is never a
  screen that opens by itself, shows at most once every three days, and never again once the
  dialog was answered "Don't allow".

## The cat's nudge

The room (`PairRoom`) keeps, per member, when they were last in the app and what the cat sent them
(`catNudges` in the object's storage, `packages/backend/pair-room/src/cat-nudge.ts`). A member is
*seen* when a socket of theirs opens or closes (the app comes to the front or leaves it), and when
they send a note or care for the cat (a widget does that too).

The room's one alarm plans the next nudge alongside deliveries. A partner is nudged when all hold:

| Rule | Value | Why |
| --- | --- | --- |
| Away for | 24 h since last seen | Someone who opens the app once a day is not away. |
| The other partner came | after the absent one left, and again since the last nudge | One nudge per visit of the partner, never a series about one visit. |
| The partner's visit is fresh | at most 48 h old when the push goes | It names what they did; later it is old news. |
| Local hours | 10:00 to 21:00 in the cat's time zone | Not in the morning rush, not in the couple's evening, never at night. |
| Per day | 1 | |
| Per week | 2, rolling 7 days | A reminder, not a nag. |
| Stop | after 3 nudges in a row with no visit | They don't want them; a visit starts the count again. |
| Switch | Settings > Cat nudges, on by default (`PUT /v1/cat/nudges`) | |

No nudge in a room without a cat or in a demo pair, and none without an APNs key. A pair from
before nudges existed starts counting from the first time either partner is seen.

The push is "Mochi is waiting for you" with what the partner did since the absent one was last in,
the most telling first: hid a toy mouse, left a note, fed, played with, cuddled the cat, or just
dropped by. The server knows no names but the cat's, so it says "your partner". It goes on the
alert lane through the delivery ledger (`cat-nudge:<at>:<user>`), so it is retried and logged like
any other delivery, and it is dropped if the partner comes in or turns nudges off before it goes.
A nudge counts against the caps when it is planned, so a failed try never sends a second one.
Tokens are never logged.

`PushReceived` and `PushOpened` with detail `cat-nudge` tell how many arrive and how many bring
someone back.
