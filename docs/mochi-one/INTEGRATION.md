# MochiOne: the new Mochi, one rigged body, behind Labs

MochiOne is Mochi as one rigged splat body that changes pose by skeletal clips, in place of the released four
models (`Mochi`, `MochiLoaf`, `MochiSleep`, `MochiStanding`). It is **off by default** and only Labs turns it on:
Settings → Labs → "New Mochi, one body (next launch)" (`labs.oneBody`). A build without Labs never reads the key,
so the App Store build shows the released cat unchanged.

The body comes from the mochi-base pipeline: the released cat's shape and fur, rigged to a 33-bone skeleton
(`out/old/rig/skeleton.json`), fur bound to the body mesh's triangles, the collar and bell as rigid unbound sets. In
the r6 export the flanks, rump and thighs carry the released cat's own fur (mochi-base `fur/body_from_old.py`); the
fur trained there before was blotchy and smeared. The r8 export cleans what showed on the one body
(mochi-base, each step on the export before it):

- `fur/backing.py`: an opaque flat splat under the tail's fur on each of its triangles, 1.2 mm under the skin and
  coloured as the fur over it. The released tail's fur is thin in places (faint outer hairs, gaps where it curls), and
  the room showed through it as pale specks; now the gaps show the tail's own colour, stripes included.
- `fur/collar_clean.py`: the collar band's baked dark smudges take the colour of the clean red around them, and its
  grey fringe over the fur the colour of that fur. The bell and its loop are left as they are.
- `fur/throat_clean.py`: the throat splats under the jaw, which came over from the released chin, take the colour of
  the fur around them, so they no longer lay a pale smear on the grey sides of her neck.

![The tail, collar and throat before and after r8](../images/mochi-one/fur-r8-before-after.webp)

The r9 export, on r8, with `fur/chin_shade.py`: close up on the window seat she still looked grimy round the neck.
Dark red and grey splats inside the band (their neighbours at rest mostly red) take the band's red; and the chin's
underside, trained dark from the reference renders' shading, which sitting bows over the front of the band as a grey
blotch, takes the light fur's colour round it. Only colours change.

![Sitting on the window seat, close: before and after r9](../images/mochi-one/fur-r9-before-after.webp)

## What she does in Labs mode

| Her state | Drawn by | How |
| --- | --- | --- |
| Sitting | MochiOne | The sit pose the clips hold, with breath, head look, ears and tail laid over it. |
| Standing up, sitting down | MochiOne | `sit_to_stand`, `stand_to_sit`. |
| Standing still | MochiOne | A relaxed stand: her body 9 mm (model) lower between her legs than the rig's rest, so knees, hocks and elbows give, and her head a little lower. Over it the `standIdle` loop (6 s) shifts her weight side to side and back to front, paws planted; it rests while she walks or turns and doesn't count as playing. mochi-base `fur/stand_relax.py`: the rig's rest is the released standing statue, four straight legs and nothing moving. |
| Walking | MochiOne | The `walk` loop (60 fps, 0.3417 m/s), paced by the distance she covers, its neck lowered as she stands. |
| Turning on the spot | MochiOne | No turn clips: the walk loop steps her round as she turns, as for a small turn. |
| Lying down (loaf) | MochiOne | `sit_to_sphinx` down; `sphinx_to_stand` up; back to sitting by `sphinx_to_stand` then `stand_to_sit`. |
| Sleeping | MochiOne | `loaf_to_sleep` down from her loaf (from sitting, `sit_to_loaf` first): her neck lowered so her chin lies on her forepaws and her face turned to the room (mochi-base `fur/sleep_face.py`: laid nose down, from the room's camera she showed only the top of her head), then curled (`fur/sleep_curl.py`): her hips turn 120° one way and her spine and head 150° back, so her trunk wraps round beside her face, which ends 30° off where it was, and her tail comes round in front of her hind paws; with breath laid over it; `sleep_to_loaf` up. Turned less than 30°, or the other way, her face turned away from the window seat's camera. In the shop's small bed she curls 0.4 of the way, her fore legs folded under her chest, and lies on it lifted 23 mm so her fur rests on its rim (`bed_tail.py` `curl`, `tuck`): fully curled she was wider than its hollow, with her paws out they lay over the rim, and let sink into it the rim cut her body off in a hard step. On the bedroom sill she turns 1.5 rad more as she lies down (`CatWalker.sleepTurn`, set by `CityRoomScene`), so she lies along it with her tail in front, not across it with her fore paws over its edge. Her lids shut while she sleeps. |
| Jumps | MochiOne | `jumpUp`, `jumpDown` (mochi-base `fur/jump_clips.py`): made in place from her stand and back to it. She gathers, springs, flies stretched, reaches for the landing and lands fore paws first; her paws leave and meet the ground at `CatClipInfo.jumpAir` (0.3 and 0.62 of the clip), and the walker carries her along the arc between (`jumpOnOne`). Her legs are solved per frame (stand_relax `plant`), so a planted paw stays put. |
| Stretch, crouch, hop, pats, pounce, spin | MochiOne | `stretch`, `bow` (her crouch), `pounce` (her hop) and `pat` (mochi-base `fur/stand_moves.py`), made in place from her stand and back like the jumps; her spin turns on the walk clips. Each frame keeps her body 6 mm (model) off the floor and each paw no lower than it stands, her legs solved again: her chest went 7 mm into the floor in the stretch, and laid flat her fore paws were hidden by it down to a few specks, so in the bow and the stretch they reach less far and stay a little up. The bow is shallow (her body 2 mm down and 8° nose down): deeper, the app's skinned fore legs went lower than the pipeline's and the floor trimmed her belly's fur. A hop lands ahead only when no piece is under her nose on the way (`hopLanding`); facing the nightstand she hopped into it. With a clip for every standing move she needs no standing splat (`standsAlone`), and the room no longer loads it. |
| Habits (groom, yawn, look, ...) and the other moves | MochiOne | No clips: her behaviour moves head, ears and tail over the pose she is in, as the released seated cat does. |

![Standing still: before (the rig's rest) and after (relaxed, shifting her weight)](../images/mochi-one/stand-before-after.webp)

In a bed whose floor is lower than its rim her tail lies over the rim (`MochiOne.bedTails.json`, mochi-base
`fur/bed_tail.py`): the shared rest poses curl it at the level she sits on, which ran it into the rim behind her. Per
bed (the donut at home, the shop's cat bed) and rest pose (sit, loaf, sleep; the cat bed's loaf keeps the clip's
tail) the four tail bones are turned, as little as will do, until the tail lies on the bed's top as
`tools/cat-motion/run.sh tops <item>` gives it, placed as the walker places her there; and for each way between two
such poses, at seven evenly spaced places along its clip. `CatOneBody.inBed` (the walker's `homeBed`, or a place's `Destination.bed`) lays
it: resting, each pose's tail on the rim; between two such poses, from the one through the way's places to the
other as the clip plays; to or from standing, that pose's turn comes in or goes with the clip. Laid, only the
tail's tip still flicks.

The donut's dish is lower than her paws: sitting, the ring in front hid her chest, and lying down (loaf, sleep) it cut
her at the chin, only her head and back showing. In the donut the solve also turns her fore legs and lifts her body
(`lifts` in the same file, model metres): sitting 11 mm, lying 42 mm, her fore paws on the ring. On a way the lift
goes evenly from one pose's to the next's and only her tail and legs are solved, so she rises with no bobbing.

Where she goes in the living room, as the contact sheet before build 89 showed it:
- sitting on the floor her tail lay up to 2 mm under it, and the floor hid all of it but its curled tip, a grey lump
  beside her: mochi-base `fur/sit_tail_floor.py` turns the tail at the end of `stand_to_sit` (3.5° at its root) to
  keep it 4 mm above the floor. At the basket she looks left of its middle (`basketLook`) so her tail lies clear of
  the rug's edge, 12 mm above the floor.
- the yarn basket: she stood at floor height less the room's 9 mm (`DioramaScene` put the visit's end at 0.014),
  and in front of its corner, so the basket hid her body and her chest went into its rim. She now stands beside it
  towards the back wall (`DecorRoom.home`'s basket follow) at floor height, facing it, three quarters to the camera.
- the ball: her heading was the way she came from her bed, her back to the room camera for the ball and her tricks;
  she turns between the ball and the camera (`DioramaScene.ballRest`).
- the window seat: in the cushion's middle facing the room her fore paws hung 3 cm over its front edge sitting and
  6-7 cm lying; she sits back along its length (`HomeCatAnchors.windowSeatTop`, `windowSeatTurn`), clear of the
  window's frame for her tail.
- the shop's cat bed: asleep her fur went through its front wall, speckled; there her body is lifted too (26 mm,
  `bed_tail.py` `body_poses`).
- her tricks peak more: a higher pounce, the pat's paw higher, a wider bow wiggle, a longer stretch.

![Before and after, the tiles that changed](../images/mochi-one/sheet-89-before-after.webp)

On a rug the walker keeps her on the floor, a centimetre under its top, and her paws sank into its pile, showing as
a pale fringe: `CatRoom.standOnRug` raises her model onto the top of the flat piece under her (`FlatSurface`), eased
over about a step at its edge. The sweep raises her the same way.

![In the donut bed: before (tail in the ring) and after (over it), from behind](../images/mochi-one/bed-tail-before-after.webp)

No animation is made up for the missing moves. Routes between poses use clips played forward; a clip played
backward is used only where no forward route exists (none with the shipped clips).

Clips meeting in a pose don't quite agree on it (the sit that `stand_to_sit` ends in lies up to 24 mm from the one
`sit_to_stand` starts from, the two sphinxes up to 11 mm apart): a clip started from a held pose blends in over
0.15 s, and a segment in a route that doesn't start where the one before ended blends in the same way.

Her eyes don't blink: the rig has no lid bones.

## On the ground

Her one body's soles end at its origin: in every pose she rests in, the lowest point of its posed mesh is within
2 mm (model) of it, and the clips are kept on the ground frame by frame (mochi-base `fur/ground_clips.py` lowers a
frame whose lowest vertex is above the floor by the root's shift; `sit_to_sphinx` and `sphinx_to_stand` lifted her
up to 7.6 mm mid-way). The Home room stands her origin `CatSeats.gap` (9 mm) above the floor and every seat, where
the released bodies' fur reaches; so there the one body is drawn that much lower (`CatRoom.catLift`), the Bedroom
stands her on its surfaces. `CatContactTests` poses the shipped body by its clips and checks, at each place she rests
(floor, donut bed's dish, window seat, cat tree, the shop's seats, the Bedroom's floor, bed and cat bed), that she
floats at most 1 mm and sinks at most 2 mm, in the room. Her splat contact shadow (`CatContactShadow`) lies on the
same surface.

![Before and after, as RealityKit draws her: floor, window seat, donut bed, cat tree](../images/mochi-one/contact-before-after.webp)

## Correctives

`MochiOne.correctives` (`MOCORR1`, written by mochi-base `fur/export_newbase.py`) holds pose-space offsets for the
hip fold: a sit and a sphinx shape per side, driven by the thigh's and shin's rotations. They run on the GPU:

- `SplatCorrectives` (in `SplatBinding.swift`) reads the file with the binding and lays the offsets out per vertex.
- Each frame `CatOneBody` weighs the shapes from the posed thigh and shin rotations: per side a Gaussian radial
  basis (sigma 18°) over the distance to each key pose, normalised with the rest pose as a key carrying none.
- `skinMeshVertices` adds the weighted offsets to each rest vertex before dual-quaternion skinning; the splats bound
  to triangles follow the corrected surface. Unbound splats (collar, bell) take no correction.

Checked offline: posing `MochiOne.mesh` from the app's clip files with these weights reproduces the pipeline's own
per-frame vertices (`verts` in the clip npz, correctives applied) to 0.03–0.08 mm median, under 0.9 mm at most (the
skin weights are quantised to 1/255), and the weights match the npz's `corrective_weights` exactly.

The Simulator draws the USDZ mesh skinned by RealityKit, without correctives.

## Files (`apps/ios`)

| File | What it does |
| --- | --- |
| `Nooki/Scene/CatClip.swift` | Clip format, sampling, routes between poses (`ClipLibrary`) and the player (`ClipPlayer`). |
| `Nooki/Scene/CatOneBody.swift` | The body: splat with GPU skinning on device, the skinned USDZ in the Simulator. |
| `Nooki/Scene/SplatBinding.swift`, `SkinSplats.metal` | Splats on the mesh's triangles; the correctives. |
| `Nooki/Scene/CatWalker.swift` | Her moves on MochiOne, and the old splats where it has no clip. |
| `Nooki/Scene/CatRoom.swift` | Loads MochiOne when Labs turns it on, and the lying splats it has no clips for. |
| `Nooki/Room/BrainCard.swift`, `Nooki/UI/Settings/LabsSections.swift` | The Labs switch and its default. |
| `Tools/import_mochi_one.py` | Brings the export and clips into `Nooki/Resources`. |
| `OurioTests/CatClipTests.swift` | Clips, routes, the shipped body's clips and correctives. |
| `tools/cat-motion` | `CAT_ONE=<Resources>` renders MochiOne with real splats on the Mac. |

The collar ring and bell are unbound splats (`0xFFFFFFFF` in `.bind`) on shared `.skin` rows: the bell on one row,
so dual-quaternion skinning moves it as one rigid piece, the ring on smooth neck rows. `skinBoundSplats` skins them
by their skin row from the PLY's rest pose, as mochi-base `collar_ring.py` expects.

## Regenerating the assets

```sh
uv run --python 3.12 apps/ios/Tools/import_mochi_one.py \
  --export ~/Developer/mochi-base/fur/out/oldshape/r10/app \
  --clips ~/Developer/mochi-base/out/old/clips/stance   # stand_relax.py on clips/ground, the two sleep clips from clips/face,
                                                        # fur/sleep_curl.py on the sleep clips, bed_tails.npz
                                                        # from fur/bed_tail.py on those clips,
                                                        # then fur/sit_tail_floor.py on stand_to_sit
(cd apps/ios && xcodegen generate)   # new clip files reach the bundle only after this
```

The app reads the export's six files (`MochiOne.{ply,skin,mesh,bind,rig.json,correctives}`) as they are, so a
newer export of the same rig can be copied into `Nooki/Resources` by hand. Until the script runs again, coats
other than grey fall back to grey (their colour files are per splat) and the Simulator's mesh keeps the old colours.

Clips are npz files of `theta` per frame (per bone a rotation vector in its own rest frame, then the root's shift);
the script writes CatClip JSON from them. The pipeline's sphinx is the app's loaf.

To check:

```sh
CAT_ONE=$PWD/apps/ios/Nooki/Resources tools/cat-motion/run.sh mochi-one day nap-walk lie sit-walk-sit
xcodebuild test ... -only-testing:OurioTests/CatClipTests -only-testing:OurioTests/SplatBindingTests
```

## What is left

- A sleep that reads as asleep: a round curl with her eyes shut. Her sleep is a lying pose, chin on her paws, and
  with no lid bones her eyes stay open. Needs lid bones and a curl corrective, turns, jumps and the habits and tricks; each one, once exported, replaces the old body
  or the behaviour-only version for that move.
- Lid bones, so she blinks.
- A phone run: splats draw only on iOS 27 devices with Apple7 GPUs. Frame time and memory (about 189k splats).
- The stills (hero, portraits, coat pickers, widgets) still come from the old models.
- Fur faults left in r9: a 1–2 mm gap on her right shoulder where the white bib shows through from behind (a few
  pixels, seen from above and behind), and a few pale broad patches on her rump while she sits. Both need a fix in
  mochi-base and a new export.
- Lying in the donut, where her tail crosses the ring's inner curve near her body, its fur is cut by the ring's mesh
  and drawn speckled (a few pixels from the room camera, plain close up). `bed_tail.py` keeps the tail over a 10 mm
  heightmap of the ring's top, which doesn't see the curve under it; it needs the ring's own mesh.
