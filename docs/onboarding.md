# First launch

## Ourio

Ourio's first launch is `FeatureOnboarding`: `OnboardingFlow` holds the pages, `OnboardingView`
draws them. The questions come from the server (`GET /v1/onboarding`) or the bundled
`Onboarding.json`, and answers queue in `AnswerQueue` for `POST /v1/onboarding/answers`.

- **Inviter:** welcome → the server's questions → together since → the cat's coat and name →
  the invite → notifications → the widget how-to → home.
- **Joiner:** "I have an invite code" on the welcome, or an invite link, opens the code page
  first (PasteButton; typed codes are tidied to the code's alphabet, and a pasted message gives up
  its code or link). Once paired the questions follow; the invite and the cat are the inviter's,
  so the coat and name pages are left out too. Each phone asks for together since, since the
  date is kept only on the phone.
- **One cat:** the inviter's phone adopts the pair's cat (`PUT /v1/cat`) once it learns of the
  pair; the joiner's phone waits for her (the room's `CatSaved` frame starts a sync) and takes her
  name, coat and pronouns. After `CatLife.joinerWaits` with no cat in the room it adopts its own.
- **The inviter learns of the pair** from `GET /v1/pair`: the invite page asks every 3 s, and so
  does the app on any screen while an invite is out; at launch and on each return to the app an
  unpaired account asks once, so a pair made while the app was closed is not missed
  (`ServerSession.watchPair`).
- **Partner names** stay on each phone; the server has none yet. A paired partner with no name on
  this phone reads "Partner" and has a person glyph instead of an initial. A link opened after onboarding, while unpaired,
  opens Home's pairing sheet with the code.
- **Under 13:** the `age-under-13` option stops onboarding on "See you in a few years". The answer
  is never sent, and the server refuses it from any build (`refusedOptions`); `AgeGateStopped`
  is counted.
- **Together since** stays on the phone, in `CoupleStore`.
- **Notifications:** the primer asks for permission only after its button is tapped, then the
  push tokens are registered as for drawings (`DrawingSync`).
- **The widget how-to** shows when the goals include `widgets` or `stay-close`.
- **Without a server** there is no code page, invite or notifications primer.
- **Invite links:** `https://<server>/i/<code>`, built by `InviteCode.link(on:)` from the host the
  app was built with (`BILLET_API_HOST`), so dev, stage and prod builds each send their own. Both
  Share buttons (the onboarding invite page and Home's pairing sheet) send the link with the code
  after it. The Worker serves the `apple-app-site-association` file for `/i/*` to both bundle ids
  (`app-links.ts`), and the app has the matching associated domain; `DeepLink.invite` also reads
  `ourio://invite/<code>`, and tidies the code (case, dashes) or leaves it empty when broken.
  The link opens the code page with the code filled in; Join is still the joiner's tap. On Home,
  unpaired, it opens the pairing sheet with the code; paired, it says the phone already has a
  partner. Without the app, the page shows the code, a Smart App Banner, the App Store link
  (`appStoreId`), "I have Ourio: open it" (`ourio://invite/<code>`) and Copy code.
- **After the install:** the page's App Store button copies the invite link first. iOS hands an app
  nothing through the App Store, so the clipboard carries it: while a link is on it, the welcome's
  join button reads "Join with the copied invite" (`detectPatterns`, no paste prompt). On the code
  page, its Paste button (a system `PasteButton`, no prompt) fills the code in one tap; the page's
  own read of the clipboard asks iOS's paste permission first. No fingerprinting or attribution SDK.
- **Typing a code:** fields show it in fives ("K7QM4 R2XHP", as the page does), keep only the
  code's symbols (`InviteCode.cleaned`), open the Latin keyboard and have a Paste button that also
  takes a whole shared message.
- **A closed app** opens again on the page it was on, with the questions and picks it had. A
  pairing that finished while it was closed moves the code page on.
- **Without a partner:** see [below](#without-a-partner).
- **Sign in with Apple** is not part of onboarding: the account is anonymous, and linking an Apple ID is
  optional, in Settings > Account (`AppleAccountSection`, under Settings' Account row). Recovering an account from the welcome is not built
  yet ([release-checklist.md](release-checklist.md) S1).

## Without a partner

About half of signed-in accounts never pair, and 40% leave the invite page with "I'll invite them later"
(admin, December 2026). Until this section, an inviter who skipped or sent the invite came to a Home that looked
like a paired one: inviting again was the avatars, Profile, "Invite your partner", "Get a code", "Send the link",
and closing that sheet dropped the shown code, so the next one replaced a link the partner might already have.

![The partner's empty avatar in the header, with the invite out and without](images/pairing/without-a-partner.webp)

- **The partner's avatar is the invite:** while the account is signed in, past onboarding and unpaired, the header
  shows this phone's avatar and, in the partner's place, an empty glass avatar with a plus (`PartnerInviteSlot`).
  A tap opens the share sheet with the link at once, making a code first when none is out (`InviteSendMachine`);
  with a code out the plus is a paper plane and a tap sends it again. A code that can't be made opens the pairing
  sheet, which says why. A long press offers "Enter your partner's code", which opens the pairing sheet; so does
  Profile's "Invite your partner". Nothing else sits over the room for it, and the slot becomes the partner's
  avatar as soon as the account is paired.
- **The pairing sheet keeps a shown code** when it closes: the partner may have the link already, and a new code
  replaces it on the server. "I have their code instead" under it goes back to the choice.
- **The cat asks** (`CatAskMachine`, `PartnerWait`): at most once a day, after the first care of the day (a pet, a
  treat) or when the app opens on a later day than the first, the cat says a line under her portrait in the header, with Invite
  and Not now. Never while an invite is out, and only on a clear World: no sheet, hint, game, Plus card or showcase.
  Covered before it is answered, it waits for the next day. After three Not nows in a row it asks once a week; an
  Invite starts the count over. It never opens a screen by itself. Counted as `TipShown`, `TipAction` and
  `TipDismissed` with `invite-cat` ([analytics.md](analytics.md)).
- **Reminders:** only when notifications are already allowed (this never asks), one local notification at 19:00 on
  the first, third and seventh day after the account was first seen unpaired, and none after. Only the next is
  pending; it is planned again each time the app leaves the front and taken back once paired (`InviteReminder`).
  A tap is `PushOpened` `invite`.
- **The funnel:** `InviteCreated` (server) → `InviteShared` (the share sheet's answer, from onboarding, the avatar's invite,
  the cat's line or the sheet) → `InviteLinkOpened` → `PairClaimed`. The avatar and the line need no event of their
  own: their shares are `InviteShared`, and the line's own steps are the hint events above.
