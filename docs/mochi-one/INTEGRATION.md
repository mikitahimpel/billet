# MochiOne: one rigged body in place of a splat per pose

Mochi lives in one rigged splat body, MochiOne, that changes pose by playing skeletal clips and
walks by a looped clip. It replaces the old four models: a seated splat, two lying splats and a
standing splat (`MochiStanding`) that walks by `Gait`. MochiOne is the default; Labs can turn it
off, and the old path stays as a fallback for one release. She uses MochiOne for everything but a
few standing tricks (see below).

## What changed

| File (`apps/ios`) | What it does |
| --- | --- |
| `Nooki/Scene/CatClip.swift` | Clip format, sampling, loops, routes between poses (`ClipLibrary`) and the player (`ClipPlayer`). The player blends 0.15 s into each new clip from wherever the skeleton is. |
| `Nooki/Scene/CatOneBody.swift` | The body: splat with GPU skinning on device, or the skinned USDZ mesh in the Simulator. It plays clips and the walk loop and lays breath, blinks, head look, ears and tail over them. |
| `Nooki/Scene/CatWalker.swift` | In one-body mode, `settle`, lying down, getting up and sleeping go through `CatOneBody.go(to:)`. Standing up and sitting down play the stand clips, and she walks on MochiOne by its loop. |
| `Nooki/Scene/CatGait.swift` | `isSquare`: every paw is back on its rest spot. |
| `Nooki/Scene/CatRig.swift` | `.rig.json` `roles` (which bone is the head, chest, hips, ears, lids and tail). |
| `Nooki/Scene/CatRoom.swift` | Loads MochiOne unless Labs turns it off, wearing the current coat (`CatCoat.bundle(poses:)` on device, a mesh texture in the Simulator). |
| `Nooki/Scene/CatDirector.swift` | `hold(rest:)` and `-catPoseScript`, which hold poses and send her off and home for recordings. A held pose also holds off the brain's trips and tricks. |
| `Nooki/Room/BrainCard.swift`, `Nooki/UI/Settings/LabsSections.swift` | The Labs switch and a "Hold pose" menu on the brain card. |
| `Tools/import_mochi_one.py` | Brings the night pipeline's files into `Nooki/Resources` (see below). |
| `OurioTests/CatClipTests.swift`, `CatCoatTests.swift` | Clip sampling, routes, turning back mid-clip, the shipped clips connecting every pose, and every coat. |
| `tools/cat-motion` | `CAT_ONE=<folder>` renders MochiOne with real splats on the Mac. Scenarios `day`, `nap-walk` and `nap-jump` cover the one body. |

### Poses and clips

Clips are named `MochiOne.<from>_to_<to>.clip.json`. A route plays the fewest clips, playing one
backward only where no clip goes that way.

| Pose change | Clip (body agent) | Frames at 30 fps |
| --- | --- | --- |
| sit → loaf (sphinx) | `liedown` | 57 |
| loaf → sit | `getup` | 37 |
| sit → stand | `sittostand` | 31 |
| stand → sit | `standtosit` | 31 |
| loaf → sleep (curl into a ball) | `curl` | 73 |

Asleep, her eyes are shut, her head look is damped and she breathes at the slowest rate.

### Walking

`walk.json` (`"loop": true` with a `"speed"`; today 31 frames at 60 fps, 0.342 m/s, retargeted
from a real cat) becomes `MochiOne.walk.clip.json`. It stays out of the pose routes and plays over
her standing pose while she travels:
- **Speed:** her usual pace walks at the clip's own speed (`CatWalker.pace`): 0.342 model m/s,
  0.23 room units a second at the home room's scale (0.68), against 0.14 on the standing body.
  The eager pace keeps its ratio to the usual one. Trips, turns and arrivals at the bed read
  well at that speed in cat-motion (`day`, `curve`), so no distances changed.
- **Pace:** its phase moves on by the distance she covers divided by its speed, not by the clock.
  At any walking pace a planted paw stays where it was set down. A small turn on the spot (under
  45 degrees) steps the loop in place, counted as `Gait` counts it.
- **Blend:** it eases in and out over 0.15 s as she sets off and stops.
- **Bend:** walking, the `walk_bend` pose (back, neck, head and tail bent left at 1.05 rad/s) is
  laid over the walk by her turn rate over that rate, clamped to 1 and mirrored for a right turn.
  It eases in over 0.12 s.

### Turning on the spot

`turn_left_90` and `turn_right_90` (1 s each) become `MochiOne.turn_left.clip.json` and
`MochiOne.turn_right.clip.json`, from standing to standing, with a `turn` in degrees. The clip's
root bone carries her round about a point between her fore and hind paws:
- **When:** standing on MochiOne with more than 45 degrees to come round, both setting off and
  turning to face a spot. The exception is setting off when she must first step clear of a piece
  of furniture (`CatTurn`'s shifted spin); that keeps the old spin.
- **How:** the body plays the clip less its yaw about that point, and the walker sets her round
  by that yaw each frame (`CatWalker.ClipTurn`), so a planted paw stays put.
- **Other angles:** she takes as many quarter turns as come nearest the angle, each with its yaw
  scaled to its share, between 0.5 and 1.5 times the clip's. 180 degrees is two full clips. A
  scaled clip's planted paws slip by the difference.
- **Slip:** follows the clip. Paced by distance, a planted paw slips only as much as it does in
  the clip.

### Handover to the standing body

With a walk loop and stand clips, she rises, walks and sits on MochiOne and never shows
`MochiStanding`. The exceptions are what only the standing body animates: jumps, the stretch
before setting off, crouch, hop and pats. There the two bodies swap with a hard cut (no dissolve),
on a frame where both stand alike:
- **To the standing body:** once the walk has eased out and the standing body's paws are square
  (at most 1 s), both stand in the rig's rest.
- **Back to MochiOne:** her walk on the standing body first eases into the rest stance. She waits
  (up to 1 s) until every paw is back on its spot, then the cut comes and she sits down by
  `standtosit`.

In cat-motion every such cut changes the outline by 1.5–4.3%, about one ordinary frame's motion.
Without a walk loop she walks on the standing body with the same cuts. Without stand clips the
swap falls back to a 0.25 s dissolve.

## Splats on the mesh's triangles

With `MochiOne.mesh` and `MochiOne.bind` (night/fur/bindfile.py) in the bundle, her splats ride the
body mesh's triangles, as the fur was trained, instead of each following four bones. Per-splat
bone skinning speckled the chest underside, tail root and nape lying down.
- **Passes** (`SkinSplats.metal`, `SplatSkinner`), one encoder: the mesh's ~35k vertices by
  their bones (dual quaternions); each of the ~70k triangles' deformation (SVD of
  F = E_posed·E_rest⁻¹); each splat at its barycentric point and normal offset, shaped exactly
  from its covariance. A splat's place and turn follow the stretch clamped to 0.5–2, its size only
  to 0.85–1.2 (`PLACE_STRETCH`, `SHAPE_STRETCH`), so fur on a fold that stretches its skin doesn't
  swell (a stepping forepaw). The fur is trained with the same two limits.
- **Floor:** a splat above her floor (model y = 0) whose 3σ edge reaches under it is pressed
  along y until it doesn't, to a fifth at most; lying, stretched underside splats otherwise show
  as grey under the floor line.
- **Unbound splats** keep their skin row: the collar and bell (rigid), and the splats round the
  eyes, which the importer unbinds so the lids still blink.
- **Layout:** the moving buffer carries the log scale too (12 floats a splat), since a splat on a
  stretched triangle stretches.
- **Fallback:** without the two files, or with Labs → Performance → "Cat splats on the body mesh's
  triangles" off, the one bone pass draws her as before.
- **Checked:** `tools/cat-motion/run.sh bind-check` then `bind_check.py` against bindfile.py's
  own posing: centres within 0.0003 mm, covariances within 2% at most, 0.00% at the 99th
  percentile.
- **Cost on an M5 Pro:** 0.30–0.34 ms a pass in real poses, against 0.08 ms for bones; about
  220 bytes read a splat against about 70. Not yet measured on a phone; scaled by bandwidth,
  an A15 might pay about +1–2 ms a pass. A pass runs only when a bone has moved, and
  `SplatSkinner.limit(toHertz:)` can cap how often.

## Where she still shows in the old models

Every live 3D view (home, City, Board, the tabletop corner and the mini-games) goes through
`CatRoom.loadMochi`, so all of them show MochiOne. Behind it, the standing splat is still loaded
for jumps and tricks, the seated rig is still read for its measures, and in the Simulator
`CatStanding.usdz` stays.

The stills all come from the old models or are drawn:

| Still | Shown in | Made from |
| --- | --- | --- |
| `Resources/Hero/Hero*-<coat>.webp` | Launch splash, onboarding welcome, every widget with her body (`CatFigure`), the Us game posters, the puzzle cat line and intro, the story case sheet | Seated `Mochi.ply` by `Tools/bake_hero.py` |
| `Shared/Resources/MochiPortrait[-<coat>].png` | Pet button and Mochi sheet, inbox, shop, Plus, Pick Tonight, onboarding speech bubble | `Cat.usdz` (seated mesh) by `Tools/make_portrait.py` |
| `Resources/Coats/Coat-<coat>.png` | Onboarding coat picker | The seated splat (#480) |
| WhoKnows, DrawGuess and DateScene art | The Us games | Drawn |
| Mood faces, SF Symbols | Widgets, mood picker, Lock Screen | Drawn |

The notification and share extensions, polaroids and moments show no cat. Outside the app, the App
Store shots (`docs/images/app-store/source/assets`) and the landing page's Mochi images were taken
from the old models; they need capturing again. To move the stills over, `bake_hero.py`,
`make_portrait.py` and `make_coat_card.py` need a MochiOne source, in her seated clip pose.

## The Labs switch

- **Settings:** Labs → "One-body Mochi (next launch)". The key is `labs.oneBody`, read when she
  loads.
- **On by default** (an unset key reads as on). Off, the old seated and lying splats are used
  unchanged. The old path also takes over if MochiOne's files are missing, or if no clip holds a
  sitting pose. Release builds have no Labs, so there only missing files bring the old path back.
- **Launch arguments for recordings** (Debug or Labs builds):

  ```sh
  -labs.oneBody YES -labs.brainCard NO -catPoseScript "away:6 home:8 loaf:7 sleep:10 sit:7 away:20"
  ```

  This holds each pose in turn for the given seconds. `away` walks her to the room's first spot and
  `home` back. Each step starts once she has stopped moving, and she is held from the start, so
  the brain sends her nowhere in between.

## Regenerating the assets

The sources are in the mochi-rig repo:
- `night/fur/export/MochiOne.{ply,skin,rig.json}`
- `night/body/clips/*.json`
- `night/body/{skeleton.json,rest.npz,skin.npz}`

To regenerate, from the repo root:

```sh
uv run --quiet --python 3.12 apps/ios/Tools/import_mochi_one.py          # every clip present
uv run --quiet --python 3.12 apps/ios/Tools/import_mochi_one.py --clip liedown=sit_to_loaf
(cd apps/ios && xcodegen generate)   # new clip files reach the bundle only after this
```

Python 3.12 is needed because usd-core has no wheel for newer versions. The tool writes:
- `MochiOne.{ply,skin,rig.json,usdz}`: the rig gets `roles` and the standing splat's lid bones.
- The clips.
- `Coats/MochiOne-<coat>.fdh` and `Coats/MochiOneColor-<coat>.jpg`.

A clip whose name is not in `CLIPS` in the script needs `--clip <name>=<from>_to_<to>`. Loops are
listed in `LOOPS` (`walk`) and keep their `loop` and `speed`. Turns are listed in `TURNS` and keep
their `turn`. The walking bend (`BENDS`) keeps only its `blend_bones`, with its rate as `bend`.

To check the result:

```sh
CAT_ONE=$PWD/apps/ios/Nooki/Resources tools/cat-motion/run.sh mochi-one day curve turn-180 nap-jump lie
xcodebuild test ... -only-testing:OurioTests/CatClipTests -only-testing:OurioTests/CatCoatTests
```

## What is left

- **Walking:** a walk and a gallop, blended by speed; nothing in between, such as a trot.
- **Simulator rendering stall:** in the Simulator, the room's own render loop (`RoomRenderLoop`,
  #899, the default) often stops drawing for 10-40 s while she moves on underneath; the heart
  bubble, which SwiftUI draws, follows her. It happens with the old bodies too, on a fresh
  Simulator with plenty of free memory, and not at all with Labs → Performance → "Room on its own
  capped frame loop" off (`RealityView`). So it is the loop's drawing in the Simulator (likely
  waiting on its two drawables), not MochiOne, and not memory. Recordings turn the loop off:
  `xcrun simctl spawn <sim> defaults write com.ourio.app labs.perf -data <hex of
  {"changed":["ownLoop"],"meter":false}>`. Whether it happens on a phone is unchecked.
- **Unwired for this release**, the clips kept in the bundle:
  - Roll over and grab: on her back, seen edge-on, the belly shows glassy streaks; the fix needs
    the fur retrained. Long strokes get the happy wriggle only.
  - Grooming the tail: grooming picks the face or the flank. Its clip is left out of the bundle.
  - Licking the lips after eating: the rig has no mouth, so it doesn't read.
  - The low loaf and its breathing loop: in the committed clip her fore and hind legs pass
    through her body, which shows as a white blob. Left out of the bundle (`MochiOne.loaf.clip.json`;
    re-importing it wires it again). Resting off her bed she sits, and her loaf is the sphinx.
- **Twitching in her sleep:** its clip was keyed on the old sleep pose, not the ball, so it is left
  out of the bundle until it is keyed again; asleep she twitches her ears only.
- **Sitting down and standing up:** for about a frame at mid-fold (about 0.47 s into sitting
  down, 0.90 s into standing up) the hind legs smear into a lump at the hock.
- **Coats:** the coat colours are moved over from the standing splat's coats, nearest splat to
  nearest splat, not recoloured from scratch. They look right in renders but haven't been checked
  on a phone.
- **No phone run yet:** splats draw only on iOS 27 devices with Apple7 GPUs. The Simulator shows
  the mesh, and cat-motion shows the splats. A phone run should also check frame time and memory
  (159k splats skinned each frame).
- **After one release:** delete the old path (`Mochi`, `MochiLoaf`, `MochiSleep`, the seated mesh
  `Cat`) and the Labs switch.
