# MochiOne: one rigged body in place of a splat per pose

Mochi can rest in one rigged splat body, MochiOne, that changes pose by playing skeletal clips.
The old way swaps between a seated splat and lying splats. Walking still uses the old standing
splat (`MochiStanding`) until a MochiOne walk clip exists.

## What changed

| File (`apps/ios`) | What it does |
| --- | --- |
| `Nooki/Scene/CatClip.swift` | Clip format, sampling, routes between poses (`ClipLibrary`) and the player (`ClipPlayer`). The player blends 0.15 s into each new clip from wherever the skeleton is. |
| `Nooki/Scene/CatOneBody.swift` | The body: splat with GPU skinning on device, or the skinned USDZ mesh in the Simulator. It plays clips and lays breath, blinks, head look, ears and tail over them. |
| `Nooki/Scene/CatWalker.swift` | In one-body mode, `settle`, lying down, getting up and sleeping go through `CatOneBody.go(to:)`. Standing up and sitting down play the stand clips. |
| `Nooki/Scene/CatGait.swift` | `isSquare`: every paw is back on its rest spot. |
| `Nooki/Scene/CatRig.swift` | `.rig.json` `roles` (which bone is the head, chest, hips, ears, lids and tail). |
| `Nooki/Scene/CatRoom.swift` | Loads MochiOne when the flag is on, wearing the current coat (`CatCoat.bundle(poses:)` on device, a mesh texture in the Simulator). |
| `Nooki/Scene/CatDirector.swift` | `hold(rest:)` and `-catPoseScript`, which hold poses for recordings. |
| `Nooki/Room/BrainCard.swift`, `Nooki/UI/Settings/LabsSections.swift` | The Labs switch and a "Hold pose" menu on the brain card. |
| `Tools/import_mochi_one.py` | Brings the night pipeline's files into `Nooki/Resources` (see below). |
| `OurioTests/CatClipTests.swift`, `CatCoatTests.swift` | Clip sampling, routes, turning back mid-clip, the shipped clips connecting every pose, and every coat. |
| `tools/cat-motion` | `CAT_ONE=<folder>` renders MochiOne with real splats on the Mac. |

### Poses and clips

Clips are named `MochiOne.<from>_to_<to>.clip.json`. A route plays the fewest clips, playing one
backward only where no clip goes that way.

| Pose change | Clip (body agent) | Frames at 30 fps |
| --- | --- | --- |
| sit → loaf (sphinx) | `liedown` | 57 |
| loaf → sit | `getup` | 37 |
| sit → stand | `sittostand` | 31 |
| stand → sit | `standtosit` | 31 |
| loaf → sleep (curl) | `curl` | 46 |

Asleep, her eyes are shut, her head look is damped and she breathes at the slowest rate.

### Handover to the walking body

The stand pose is the rig's rest, which is the standing splat's stance. The two bodies swap with a
hard cut on a frame where both stand alike:
- **Rising:** the cut comes at the end of `sittostand`.
- **Sitting:** her walk first eases into the rest stance, she waits (up to 1 s) until every paw is
  back on its spot, and then the cut comes.

If a body has no stand clips, it falls back to a 0.25 s dissolve.

## The Labs flag

- **Settings:** Labs → "One-body Mochi (next launch)". The key is `labs.oneBody`, read when she
  loads.
- **Off by default.** Off, the old seated and lying splats are used unchanged. The old path also
  takes over if MochiOne's files are missing, or if no clip holds a sitting pose.
- **Launch arguments for recordings** (Debug or Labs builds):

  ```sh
  -labs.oneBody YES -labs.brainCard NO -catPoseScript "sit:10 loaf:10 sit:12"
  ```

  This holds each pose in turn for the given seconds.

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

A clip whose name is not in `CLIPS` in the script needs `--clip <name>=<from>_to_<to>`.

To check the result:

```sh
CAT_ONE=$PWD/apps/ios/Nooki/Resources tools/cat-motion/run.sh mochi-one lie sit-walk-sit
xcodebuild test ... -only-testing:OurioTests/CatClipTests -only-testing:OurioTests/CatCoatTests
```

## What is left

- **Curl:** the clip (05:29) doesn't read as curled up yet. Her head tips back and rolls with the
  face up, when it should tuck toward the tail; the neck bones `spine.004`–`.006` turn 15–25°
  each. An earlier version smeared the face from the front. It needs a new clip from the body
  agent. Deleting `MochiOne.loaf_to_sleep.clip.json` makes her sleep in the sphinx again.
- **Walking:** she walks on `MochiStanding`. A MochiOne walk loop needs its feet planted by
  `Gait`, not played as a fixed clip.
- **Coats:** the coat colours are moved over from the standing splat's coats, nearest splat to
  nearest splat, not recoloured from scratch. They look right in renders but haven't been checked
  on a phone.
- **No phone run yet:** splats draw only on iOS 27 devices with Apple7 GPUs. The Simulator shows
  the mesh, and cat-motion shows the splats. A phone run should also check frame time and memory
  (159k splats skinned each frame).
- **No proof since the stand clips and the cut:** the last Simulator video (sit → sphinx → sit) was
  recorded before them. Proof of those is in cat-motion only.
- **Before a PR:** decide whether the flag stays in Labs or becomes the default, and when the
  lying splats it replaces are deleted.
