# cat-motion

Plays a fixed set of the cat's moves on the Mac and records them, to see and measure how she moves
without a phone or a person.

It compiles the app's own cat files (`Sources/CatMotion/Cat` links to `CatWalker`, `CatGait`,
`CatRig`, `CatBehavior` and `CatPace` in `apps/ios/Nooki/Scene`), reads her splats, skins and rigs
from `apps/ios/Nooki/Resources`, skins them with the app's `SkinSplats.metal`, and draws the result
with a small Gaussian splat renderer of its own (`Shaders/Splat.metal`), since RealityKit draws
splats only from iOS 27.

```sh
tools/cat-motion/run.sh <label> [scenario ...]   # all scenarios without names
tools/cat-motion/compare.sh <before> <after>     # stacked movies and the numbers of both
tools/cat-motion/run.sh report <label> ...       # the numbers again from the samples a run left
tools/cat-motion/run.sh fit ["<start>" [held index ...]]   # search for the swap posture
tools/cat-motion/run.sh poses "<15 numbers>" ... # candidates' standing body beside the seated one
```

`CAT_LIVELY=<seed>` gives her the attention of the Labs switch Lively cat (docs/cat-alive.md), the same
for the same seed; `CAT_NUMBERS=1` draws nothing and leaves only the samples and the report, in
seconds. With `CAT_ONE`, `CAT_HOLDS=1` has the seated and lying splats draw her while her one body
holds their poses, as the Labs switch Pose splats when still.

`fit` searches the standing rig's postures for the one whose outline lies closest on the seated
splat's from six sides (`Fit.swift`); `CatWalker.Posture.sit` and `swapLean` come from it, with the
pitch held upright, since the closest outline overall is a flat crouch that does not read as sitting.

Each scenario leaves `<scenario>.mp4` (room view left, side view following her right, 60 fps),
`<scenario>.json` (a sample per frame) and `<scenario>.txt` (the numbers) in
`~/Library/Caches/cat-motion/<label>/`. Scenarios are in `Scenarios.swift`.

Scenarios with a `layout` play in the Home room as the player arranged it (`DecorLayout`): she goes round its
pieces by the room's own floor plan, the picture has each piece's floor space as a box, and the report says how
deep her body got into one.

## The sweep

```sh
tools/cat-motion/sweep.sh "$(artifact-dir billet-cat-sweep)" [--quick] [--only <room>[;<room>...]] [--worst <n>]
tools/cat-motion/sweep.sh <out> --collect --points "<step> · <part> · <piece>"   # which of her points go in
tools/cat-motion/sweep.sh <out> --collect --show "<room>|<step>|<piece>"         # film any step
tools/cat-motion/run.sh tops <item> [<step mm>] [<u> <v> <eighth turns>]          # a piece's top, from above
```

Every activity of hers at every piece, numbers only, in one process (`Sweep*.swift`):

- **Rooms** (`SweepLayouts`): the room as it comes; each floor piece, the room's own and the shop's, stood
  elsewhere and turned (three places for the room's own and for the pieces she uses, one for the rest, picked by a
  seed of the piece's own); twelve rooms rearranged at random with CatWaysTests' generator and seed.
- **Her places** (`SweepVisits`): her bed and every visit, with the app's own paths, mirrored from
  DioramaScene.arrange and RoomController+Decor's cat(places:). A change there has to be made here too. Her points
  on the room's own pieces (`HomeCatAnchors`) and every stop and approach (`DecorLayout`) are the app's own.
- **The tour** (`SweepTour`): from her bed, every way between two of her places once, and at each place the first
  time, each rest pose she may take there and the four moves on the spot (pounce, spin, pats, crouch). Each room
  plays it with Lively off and with Lively seed 9.
- **The check** (`SweepSolid`, `SweepRoom`, `SweepRun`): every third opaque splat of hers against each piece's
  mesh (`itemTriangles`, drawn flush as the room draws it), the room's fixed furniture, the walls, the baseboards
  and the floor. A mesh is voxelised once (3 mm), inside voted by rays along three axes part by part, depth the
  distance to the nearest outside cell. `CAT_BOXES=1` uses boxes from the catalogue instead.
- **Contact or through**: a point of her underside (the lowest fifth of each body in its splat file) up to 15 mm
  under the top of what it is in, while she stands on that top, is contact; any other point deeper than 5 mm, with
  at least 3 such points in a frame, is passing through. The report ranks by how deep a part of her other than
  her underside went (her body through something) and lists apart the cases where only her paws or belly sank
  deeper than they may.
- **How often** (`SweepFrequency`): the app's brain and script over four simulated days, per hour the room is open.

It writes `report.md` (ranked), `findings.csv`, `findings.json`, `events.jsonl` and, under `worst/`, a movie and a
still of each of the worst cases played again (the piece see-through over her, her points through it in red).
`--points` prints, for the worst case matching, her points inside the piece in her own frame (ahead is -z), to see
which part of her goes in; `--show` films a step whether or not she goes through anything, into `shown/`; `tops`
prints a piece's model height on a grid, to read a seat or a stop off it.

## The numbers

- **Inside a piece**: in a furnished scenario, how deep points round her standing body (nose, cheeks, shoulders,
  flanks, rump) are inside a piece's floor space while she is on the floor, and for how long. Her own bed and a
  basket she reaches into count too, so read it piece by piece.
- **Stance paw slide**: how far paws that are on the floor travel along it, in room units / 1000.
- **Dead still inside a move**: time she is frozen while the walker still has steps queued.
- **Full stops within an errand**: times she stops and sets off again before she is done.
- **Turning done while walking**: share of all turning that happens while she travels.
- **Swap**: share of the side silhouette that changes in the frame one splat replaces another,
  beside what changes in the frames around it.
- **Pose change**: for a change of posture in place, how far apart in time her parts pass half way
  (0 ms is one synchronous morph), and the largest overshoot.
- **Head turns at rest**, the **holds** between them, how many **an ear led**, and how often an ear
  moves with the head still.
- **Head held still**: the share of her rest the head does not move for half a second or more, and
  in how many of those holds an ear or the tail's tip does.
- **Errand, before and after**: seconds from being sent to her body stirring, and from her last step
  to sitting, with how far the head turned meanwhile.
- **Walking**: quick head moves on the way, and how far the ears swing.

## What it cannot show

RealityKit's own splat shading, the room's light and shadows, the phone's frame pacing and skin-rate
limits, and the mesh the Simulator and older phones draw. Her idle habits draw from the system's
random numbers, so two runs differ a little in the head, ears and tail at rest.
