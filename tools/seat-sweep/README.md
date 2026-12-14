# seat-sweep

Checks the cat's jumps onto a seat against the models the room really draws, on the pc (Linux, Blender),
with no Mac build. `DecorLayout`'s own checks (`CatHop`) use a box per piece; this one uses the meshes.

```sh
source ~/swift-toolchains/env.sh
swift run -c release --package-path tools/seat-sweep seat-sweep sweep.json
blender -b --python tools/seat-sweep/check_sweep.py -- <Room dir> sweep.json
```

`seat-sweep` writes the points round her standing body (`CatHop.sweep`, the profile `CatHop.depth` uses)
for every step of each jump the room plans, the takeoff first and the landing last, in room metres.
`check_sweep.py` loads `Room_furniture.usdz` and every `Base_<piece>.usdz` at its home cell and prints,
per jump and piece, how much deeper any point goes into the model than it already is at the takeoff or
the landing, and the deepest it goes at all (her paws rest a few millimetres into a rug or a cushion).

Inside means each of three rays from the point crosses the model's surface an odd number of times; the
fixtures are open shells (rings, discs), which fool a single ray.

To add a seat: plan it in `DecorInterface` as `DecorLayout.cabinetLid` does (top point, facing, takeoff,
refusal), add its jumps to `main.swift`, and run both steps.
