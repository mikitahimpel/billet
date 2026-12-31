# Scene loading: the room is never seen empty

The Room (RealityKit) is not drawn yet at launch, and it is torn down or stopped and drawn again many times
after that: another tab, a sheet, the background, a switch of rooms, a game in its own corner, a rebuild. This doc
lists every such case as measured, the one treatment they all get, and what it can't do yet.

Code: `RoomCoverMachine` (`packages/ios/features/Sources/RoomInterface`), `RoomCover`, `RoomController+Cover`,
`RoomPixels` (`apps/ios/Nooki/Room`), `LaunchSplash` and `HomeView.lift()`, `RoomEvent.drew`.

## How it was measured

- iPhone 17 Pro Simulator, iOS 27.2, Debug build, on the shared Mac. Its load average was 300 to 860 the whole
  time (other agents' builds), against the 40 `nix run .#test-ios` waits for. Every time below is a time on that
  Mac: read them as orders and as before/after on the same machine, not as what a phone does.
- `SceneTrace` (`apps/ios/Nooki/Perf/SceneTrace.swift`, Debug only) logs each step with the media time:
  `log stream --predicate 'subsystem == "com.ourio.app" && category == "scene"'`. Launch steps are in
  `LaunchSignposts` (category `launch`, milliseconds since the process started).
- Each case was recorded with `simctl io recordVideo` and driven with agent-device; the clips below are cut from
  those recordings (220 px, 8 fps). The full recordings are not in the repo.
- No device: the owner's iPhone was paired but not attached, and a debug build was not installed over its app.

## What a user saw (before)

The room is shipped on a `RealityView` (`PerfSuspect.ownLoop` is off). While no room can be seen its view shrinks
to one point (`RoomViewSize`), as a `RealityView` renders every frame it exists.

| Case | Today | Time | Cause | Treatment |
| --- | --- | --- | --- | --- |
| Cold launch | The splash (cat, name, dots), then the room with no furniture and no cat; the pieces pop in, then her | Splash lifted at 15.1 s after the process started; the furniture was logged after it, the bare room filmed for 2 s | The splash lifts on a 6 s cap; the room had not finished loading under the load | The splash waits on `RoomEvent.drew` (built, furnished, with her); with a picture kept, no splash at all |
| Launch, room picture kept | (did not exist) | | | Home's first frame shows the Living room's picture; the live room fades in under it once whole |
| Back to World from a tab | Backdrop and heart bubble only, the room missing | 1.4 s | The `RealityView` grows back from a point and draws late; the old stand-in lifted after 0.15 s, on the first scene tick | The cover with the screen as it was, until the room has drawn whole |
| A full-height sheet closes (Inbox, composer, Draw, profile) | Backdrop and heart bubble, no room | 26 s to over a minute | #794: on the Simulator the `RealityView` presents nothing after it grows back, though it ticks | The cover with the room as it was; see Limits |
| Short trip to the background | Seamless | 0 | The view keeps its size outside the front, and the system's own snapshot covers the switch | The same cover, which lifts at once |
| Long trip to the background | As a short one while the process lives | | | |
| Memory pressure, the system dropping the app | A cold launch | | The app has no memory-warning handler that frees the scene; jetsam ends the process | The kept picture: the next launch opens on the room |
| Room switch, first visit to the Bedroom | The Living room held 2.5 s with the heart bubble moving over it for the new room's cat, then a cut | 2.5 s | The City is built on the main thread (0.3 s) and draws late | The cover, then a cross-fade |
| Room switch, back to the Living room | The Bedroom stayed under the "Living room" label | over 3 s | The same as #794 | The cover; see Limits |
| A game in its own corner starts | A quarter second of empty backdrop with a stray square, then the kitchen | 0.25 s | The corner is drawn before its camera and cat are placed; `GameSession` waits 3.3 s for the corner here | Not changed: the corner is the game's own scene (`GameView`), outside the Room's view |
| The game ends | The cat leaves the kitchen, the empty backdrop, then the room fades in | 0.25 s | The room's root is disabled while paused under the corner | The cover over the backdrop: the room fades in once drawn |
| Laser (played in the room itself) | Nothing to fix | | The room stays on screen | |
| Decorating | Nothing to fix | | The same scene stays on screen in its arranging mode | |
| Opening from a widget, a push or `ourio://room` | Like the tab return, the background return or a cold launch | | `DeepLink.room` only sets the tab to the World | The same cover. Not recorded: `simctl openurl` puts up an "Open in Ourio?" alert that kept coming back |
| Coat changed (the joiner gets the pair's cat) | The room is rebuilt in place: popping furniture and cat | | `coatChanged()` drops every room and builds them again | The cover with the room as it was, in the old coat, until the new one is whole. Not reproduced: needs a pairing |
| Labs: room shell baked (`-labs.roomShell baked`) | The same as live | | The shell is one model; the furniture and the cat still load as before | The same cover. One launch under load 860 ran past the 8 s wait: the cover lifted, the furniture came 0.8 s later |
| Labs: room on its own frame loop | The room's last frame stays on screen while paused | 0 | `RoomRenderLoop` keeps its layer and never shrinks | The same cover, which lifts at once |

Clips, before:

| Launch | Tab return | Sheet closed | Room switch | Game ends |
| --- | --- | --- | --- | --- |
| ![](images/scene-loading/before-cold-launch.webp) | ![](images/scene-loading/before-tab-return.webp) | ![](images/scene-loading/before-sheet-close.webp) | ![](images/scene-loading/before-room-switch.webp) | ![](images/scene-loading/before-game.webp) |

## The treatment

One rule for every case: **the room's place is never shown empty or filling in. Something finished stands there
until the room has drawn whole, then fades out over it.**

- **At launch: the splash, every time.** Mochi on the warm stage, the name and three dots (`LaunchSplash`), until the
  room has drawn whole, then it fades and grows a touch as the room is revealed under it: one movement. The
  Living room's picture kept from the last session (`RoomKeptPicture`) is gone: it stood over the live room and let
  touches through, so a drag during loading turned the room under a still one and two rooms showed at once (TF 86).
- **In the app: a picture of the room** as it last was, taken the moment it leaves the screen (a tab, a sheet, a
  room switch, a game). A picture is the room itself, so it is never a "missing" look.
- **With no picture** (a new coat, a sheet that was already presenting when the room left), the room is held
  invisible on the warm backdrop and fades in once whole. A picture of the other tab's place counts as none: the
  World's rooms never stand in for Moments' board, or the board for them, since the picture carries that tab's
  header.
- **When it lifts.** On `RoomEvent.drew`: the room waited on is built, finished (`DioramaScene.isReady`:
  furnished, with her walker), driven, its view back at full size, and its frames have reached the screen. Never
  later than `RoomCoverMachine.longestWait` (8 s): a cover that never lifted would hide a room that works.
- **How it lifts.** A fade, `Motion.fade(Motion.standard)` (0.35 s), the scale's own. Nothing moves: the picture
  and the room are the same place from the same camera, so a fade is the honest transition, and it is already what
  Reduce Motion asks for. Where she moved meanwhile, she is seen settling into her new spot as the still fades.
- **Touches** end on whatever stands in, the splash or the cover, until it has gone: the room's gestures are off
  while it loads, a tap on her during the fade included. While it stands, VoiceOver reads the cover as "The room is
  loading" (`room-cover`); `RoomLoadingTests` drags across both and checks they take the touch.
- **The launch screen** stays the splash's warm dark colour. A launch screen is a fixed asset iOS caches; a picture
  of the room in it would show the wrong coat or furniture, and a room before onboarding.

Clips, after (on the shipped `RealityView`, then on the room's own frame loop):

| Launch, first | Launch, picture kept | Tab return | Tab return, own loop | Sheet closed | Room switch |
| --- | --- | --- | --- | --- | --- |
| ![](images/scene-loading/after-launch-first.webp) | ![](images/scene-loading/after-launch-kept.webp) | ![](images/scene-loading/after-tab-return.webp) | ![](images/scene-loading/after-ownloop-tab-return.webp) | ![](images/scene-loading/after-sheet-close.webp) | ![](images/scene-loading/after-room-switch.webp) |

The "picture kept" launch is no longer how a launch looks (see "At launch" above); the clip stays as the record
of what was tried.

## How it is built

- `RoomCoverMachine` (RoomInterface): `live`, `away(stand)`, `waiting(stand, wait)`, `lifting(stand, wait)`; events
  `left(pictured:)`, `pictureElsewhere`, `shown`, `drew`, `waited(id)`, `faded(id)`. Each wait carries an id, so a late wait or fade is
  a legal event that changes nothing. The table, rejected pairs included, is in `RoomCoverMachineTests`.
- The stage tells the controller (`RoomHost.swift`): `coverLeft()` when the room's visibility drops, when the scene
  is replaced and when a corner game starts; `coverShown(scene)` when it is back. `coatChanged()` does both around
  its rebuild.
- `RoomCover` sits in `RoomHost` over the stage, under everything the shell draws. The shell sees only
  `RoomEvent.drew(scene)`: the splash lifts on the first.
- The shell's own stand-in (`worldSnapshot`, `roomLive`, `nextFrame()` in `HomeView`) is gone; the room switch
  keeps only its sequencing.

## Limits

- **On the Simulator the `RealityView` can stay blank after it grows back (#794), and nothing the app can read
  says so.** Its scene keeps ticking, and once the view has shrunk to a point, `drawHierarchy` and the view's own
  `snapshotView` read it as empty even while the screen shows it. So on the `RealityView` the cover lifts on "whole,
  full size, eight frames ticked since" (`RoomController.settleFrames`), plus the pixel read where it works (before
  the first shrink). On the Simulator the cover then lifts onto #794's blank (the "Sheet closed" clip). Whether a
  phone presents within those frames is not measured: no device was attached.
- The picture taken on the way out is the window's (`UIWindow.snapshotView`), the only copy that holds the room
  after a shrink; it includes the bars, which are drawn again live over it. It is skipped while something is
  presented (a hint's popover), as the shell's old stand-in did, and the room then fades in on the backdrop.
- On the room's own frame loop (`RoomRenderLoop`, Labs) none of this applies: its frames are counted as they are
  presented, its last frame stays on screen while paused, and it never shrinks. Moving the room to it by default
  would make the cover exact; that is a perf decision of its own (docs/perf/idle-world-heat.md).

## Cost

- Launch: no picture is read or kept any more. Whole-launch times on this Mac moved with the load (Home's first
  frame at 5.3 to 6.9 s before, 9.7 to 12.9 s after, at load 300 to 860) and say nothing about the change.
- Memory: in-app pictures are the system's window snapshot, as the shell's stand-in was. The app's footprint after
  a launch with the cover was 192 MB (peak 269 MB) on the Simulator.
- While the cover waits, the room's pixels are read at most every 0.1 s, a 12 x 26 sample.

## Not reproduced or not verified

- Anything on a phone, the memory-pressure drop included (the Simulator never evicts it).
- The coat rebuild (needs a pairing) and opening from a widget, push or link (the Simulator's open-URL alert).
- Decorating and the laser: read from the code, not recorded.
- The game's end after: its recording began after the moment; the log shows the cover lifting 67 ms after the room
  was shown again.
