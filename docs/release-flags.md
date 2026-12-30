# Release inventory: experiments, flags and test paths

App Review guideline 2.5.19 forbids experimental or unfinished features in the shipped app (issue
#99). This is every experiment, flag and test path in the app and on the server, with what to do
about it before the first release. "Owner" means a product choice that this page does not make.

## Server flags (`registry`, `packages/backend/flags/src/experiments.ts`)

All are `draft`: no pair gets a variant unless the owner starts one or overrides a pair. Delivered
by `GET /v1/flags`; a variant the app lacks is ignored.

| Key | Kind | Default | Release |
| --- | --- | --- | --- |
| `payments` | flag | `off` | **Keep, fixed `off`.** No coin purchases in the first release. Never start it before payments ship (`docs/payments.md`). |
| `plus` | flag | `off` | **Keep, fixed `off`.** Ourio Plus, the monthly parcel ([subscription.md](subscription.md)). Off, every `/v1/plus` route is a 404 and the app shows no Plus row or card; tier lists and the couple quiz answer `plus: "closed"` and show nothing that only Plus opens, and tier lists drop their one-free-game limit ([tier-lists.md](tier-lists.md#rules)). Turn on together with `payments` for the review that ships packs and Plus. Dev ignores it; a declared 13-17 account gets the 404 on every stage. |
| `play-place` | flag | `off` | **Keep, fixed `off`.** The chest "Play together" in Release, and the Plus rule of its games: one free game of each ([games-in-room.md](games-in-room.md#ourio-plus)). Targeting `minAppVersion` 1.2. Turn on with `plus` for the review that ships them. Dev ignores it. |
| `pick-tonight` | flag | `on` | **Keep as a kill switch, fixed `on`.** It is a shipped feature with a safe off. |
| `cat-school` | flag | `off` | **Owner.** Tricks, stars and routines (`docs/cat-school.md`). Leave `draft`/`off` until the owner starts it. |
| `mischief` | flag | `off` | **Owner.** Hide and seek with the toy mouse (`docs/mischief.md`). Leave `draft`/`off` until the owner starts it. |
| `rooms` | experiment | `both` | **Owner.** Living room vs Bedroom vs both. Until decided, leave it `draft` so every pair gets `both`. |
| `home-layout` | flag | `classic` | **Owner.** Home variants (`immersive`, `living-window`, `night-and-day`). Leave `classic` until chosen. |
| `room-lighting` | flag | `amber-lantern` | **Owner.** Room lighting variants. |
| `window-view` | flag | `suburb-night` | **Owner.** Window views. |

Each of the four owner flags is read by the app (`WidgetFeatures`, `RemoteFlags.Experiments`), so
none is dead. When the owner picks, the loser variants go: remove them from the registry and the
Swift choices in one PR, so the app never ships a variant it cannot show.

## App: screens and settings that ship

- **Settings > Labs** (`SettingsView.swift`, `Settings/LabsSections.swift`; the old Testing section is now Labs · Test tools) is compiled into Debug, and into a
  Release build only with `BILLET_LABS=YES` (`project.yml`). The TestFlight workflow never sets
  it, so the uploaded binary, which App Review and the App Store get, has neither, and
  `check-archive.sh` fails when `BilletLabs` is not `NO`. Labs holds:
  - *Cat brain* and *Cat brain card* (owner: the brain is the cat's behaviour, the card is a
    debug view of it, so the card should not ship);
  - *Show all hints now* (a testing tool: remove from release or hide behind `#if DEBUG`);
  - *Style* (`StyleGallery`, owner: the style variants);
  - *Rooms* (a per-phone override of the `rooms` experiment, owner with the flag).
  - *Window view* (the bedroom window's view and weather; a release build always shows Suburbia in clear weather, `WindowChoice.defaultChoice`);
  Recommendation: ship Labs only in debug and TestFlight-internal builds, and have the release
  build use the owner's chosen fixed values. Hidden settings are still shipped code, so removing
  the section is better than hiding it.
- **Settings > Labs · Test tools > Pair with a demo partner** only appears when the server answers the
  demo partner route. Only the dev stage mounts those routes, so prod never shows it. Keep, but
  see "App Review" for how the reviewer pairs.
- **Onboarding > "Try with a demo partner"** is the same dev-server path. Same answer.

## App: compiled out of Release (`#if DEBUG`)

Not in a release build; listed so nobody counts them. The `-perf.script` hooks (`OurioPerf`, `ScenePerf`,
`-perf.hud`, `-perf.game`, `-perf.pieces`, and the `perf.script` check in `Hints.swift`) are compiled in
Debug and in a Release build made with `BILLET_PERF_HOOKS=YES` in the environment (`project.yml`
`PERF_HOOKS_YES`, and `pet`'s `Package.swift` for `ScenePerf`). Only the perf CI
(`.github/scripts/build-perf.sh`) and `apps/ios/scripts/perf/measure.sh --build` set it; the
TestFlight workflow never does, and `check-archive.sh` fails an archive whose binary contains the
hooks' strings or type names (#515). A Labs build does not have them either. Launch arguments for screenshots:
`shotMoments`, `shotMoment`, `onboardingOpen`, `catCoat`, `inboxFixture` (`InboxFixture.swift`),
`hint`, `uitestNoHints`, `uitestWhatsNew` (What's new over a launch that skips onboarding by argument,
which otherwise gets none), `tab`, `shopItem`, `shopSet`, and `ShopFixture`. Push tokens register
for the APNs sandbox in Debug and for production otherwise (`DrawingSync.swift`).

## App: reachable in a release build

- **Mock store.** `BILLET_PAYMENTS` defaults to `mock` for local builds: the mock store credits
  coins without money on dev, and like StoreKit it sells only while `payments` is `on`. The
  TestFlight workflow builds with `BILLET_PAYMENTS=storekit` unless the run's `payments` input
  asks for `none` (no store linked), and `check-archive.sh` fails a store other than the one asked
  for, and the mock always. A StoreKit build sells only while `payments` is `on`.
- **Sell coin packs** (Labs → Test tools): opens the Coins sheet's packs on this phone while
  `payments` is off, for a sandbox purchase on dev (`RoomsChoice.servedFlags`). Compiled out of a
  build without Labs.
- **`XCTestConfigurationFilePath`** in `OurioApp.swift` only detects a test host; no behaviour
  for users.

## Server: test paths

- **Demo partner routes** (`packages/backend/demo-partner`): mounted only when
  `settingsForStage(stage).devTools` is true, which is the `dev` stage only. Keep.
- **Demo rooms** (`DemoRoom`, `/demo`, `packages/backend/platform/src/demo-*`): the old test-room
  service. Bound only on the `dev` stage in `alchemy.run.ts`, and nothing in `apps/ios` or
  `packages/ios` calls it. **Remove before release**, in its own backend PR: deleting a Durable
  Object class needs a `deleted_classes` migration and a deploy, and `docs/privacy.md` has a
  "Test rooms" paragraph to delete with it. Not done here.
- **Payments dev tools** (Xcode transactions, mock purchases): dev stage only. Keep.

## Removed in this PR

Nothing. Every client flag above is read by the app, so none is dead, and the dead server
test path (demo rooms) needs a migration and a deploy that this docs PR must not carry.

## A release check (#37)

Fail the upload when any of these is true:

1. The build's store is not the one the run asked for (`none` by default, `storekit` on request),
   or it is the mock (checked by `check-archive.sh`).
2. The Labs section (checked by `check-archive.sh`) or the `-perf.script` hooks (`check-archive.sh`, #515) are still compiled into
   Release.
3. `registry` has a flag whose status is `running` or whose `default` differs from the table
   above.
