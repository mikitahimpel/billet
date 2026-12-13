# App Privacy answers (App Store Connect)

The answers for App Store Connect > App Privacy, kept in step with
[privacy-policy.md](privacy-policy.md) and the manifests in `apps/ios/*/PrivacyInfo.xcprivacy`.
Change all three together whenever the usage counts (`docs/analytics.md`) or the data the app
stores change.

**Tracking: No.** Nothing is linked with other companies' data, nothing goes to data brokers or
ad networks, no App Tracking Transparency prompt. The one third-party SDK is Sentry's, for crash
reports only (below).

Every type below is **linked to the user** (it is stored per account) and **not used for tracking**.

| Data type | Purpose | What it is |
| --- | --- | --- |
| Contact Info > Name | App Functionality | The name you give in onboarding and the name your partner calls you. Typed by the user, not taken from Apple. |
| Identifiers > User ID | App Functionality | The account behind the anonymous key, the session and, when the user links Sign in with Apple, Apple's private user identifier (its `sub`). |
| Identifiers > Device ID | App Functionality | A random device ID, never the advertising identifier. |
| User Content > Photos or Videos | App Functionality | Photos and drawing images sent in notes and Moments. |
| User Content > Other User Content | App Functionality | Drawing strokes, Pick tonight swipes, Who knows who answers, wishes. |
| Usage Data > Product Interaction | Analytics | The usage counts and events in `docs/analytics.md`. |
| Other Data Types | App Functionality | Onboarding answers (age range, goals), push token, app and iOS version. |

**Not linked to the user** (`AppFirstLaunched`, `docs/analytics.md`): the first launch's report,
sent before any account and never joined to one. Declare **Usage Data > Product Interaction**
(Analytics, not linked, no tracking) and **Identifiers > Device ID** (Analytics, not linked, no
tracking) for its random install id, which Apple's definition of a device-level identifier
covers. With it go the App Store country, the link's campaign and the app and iOS version, all
under the same answers. The invite page's daily count of openings keeps nothing about anyone.

**Crash and performance reports, not linked to the user** (Sentry, `docs/analytics.md#crashes`):
declare **Diagnostics > Crash Data** (crashes, from the SDK's crash handler and MetricKit) and
**Diagnostics > Performance Data** (hangs, slow launches, CPU and disk write exceptions from
MetricKit), each App Functionality, not linked to the user, not used for tracking. Sentry keeps the
IP address each report arrives from and derives a coarse location from it, so also declare
**Location > Coarse Location** (App Functionality, not linked to the user, not used for tracking).
A report carries no id, name or content of ours and no install id, so it is never joined to an
account. Only builds made with a DSN send them (TestFlight and App Store builds from the workflow
once `SENTRY_IOS_DSN` is set).

**Not collected:** email address (Sign in with Apple is asked for no scopes, so Apple sends no name or email; the server keeps a placeholder address, never the user's), phone number, precise location (the coarse location above comes from crash reports only), contacts, browsing or search history,
purchases (coins are earned in the app; buying them is off in the first release, so revisit
**Purchases** when `payments` is turned on), financial info, health, sensitive info, other diagnostic data.

**When `payments` or `plus` is turned on**, add **Purchases > Purchase History** (App
Functionality, linked to the user, no tracking): the coin packs a pair bought and, for Ourio Plus,
the paying account, plan, Apple transaction ids, period dates, renewal, grace and refund state, and
the parcels opened. Add `NSPrivacyCollectedDataTypePurchaseHistory` to
`apps/ios/Nooki/PrivacyInfo.xcprivacy` in the same change. Not done yet: both flags are off for the
first release; the owner decides when the release that turns them on is submitted.

## Manifests

`apps/ios/Nooki/PrivacyInfo.xcprivacy` declares the types above and these required-reason APIs:
UserDefaults (`CA92.1` the app's own settings, `1C8F.1` the App Group it shares with its
extensions) and system boot time (`35F9.1`, elapsed-time measurement in the drawing canvas).
`OurioWidgets`, `OurioNotifications` and `OurioShare` collect nothing of their own and declare
UserDefaults `1C8F.1` for the App Group. All four set `NSPrivacyTracking` to false with no tracking
domains. Check the list when adding an SDK or an API Apple lists as required-reason.

## Open points for the owner

- Name is declared collected because onboarding stores it with the account; `docs/privacy.md` used
  to say contact info is not collected. Say so in the policy (the draft does) or stop storing it.
- In-app account deletion is in Settings (`PartnerAndAccountSections.swift`, `DELETE /v1/account`).
  A linked account first runs a fresh Sign in with Apple and sends its `appleAuthorizationCode`, so
  the server revokes Ourio's Apple token (guideline 5.1.1(v)); an unlinked one deletes as before.
- Linking Apple adds no data type: Apple's identifier is the **User ID** already declared in the
  table and in `apps/ios/Nooki/PrivacyInfo.xcprivacy` (`NSPrivacyCollectedDataTypeUserID`, linked,
  App Functionality, no tracking). The App Store Connect App Privacy answers do not change.
