# Games cabinet (experiment)

Branch `exp/games-cabinet`, draft PR #1043. Not merged without the owner's word.

The Living room's nightstand becomes a 2 x 2 cubby cabinet, one cubby per two-player game, and the cat
can jump up and rest on its bare lid. It is the first seat planned with the cat's whole body checked
against the room's real models, so the same steps can fix the other seats (tunnel, box, sofas).

## The model

`apps/ios/Tools/make_cabinet.py` builds `Base_nightstand.usdz` with `make_room.py`'s own shapes,
palette and bevels. The nightstand's footprint (0.21 x 0.23 m), lid height (0.217) and catalog id
(`base-nightstand`, now titled "Games cabinet") stay, so saved layouts and the games' tap target keep
working.

| | Nightstand | Cabinet |
| --- | ---: | ---: |
| Triangles | 6,092 | 2,628 |
| Entities | 1 | 9 (`Solid`, 4 `Prop_<game>`, 4 `Glow_<game>`) |
| Materials | 10 | 14 |

- `Prop_<game>` (draw, cards, grid, climb) are each game's things, separate so the app can slide a
  waiting game's things out by `WAITING_PULL` (3.5 cm). They cost 4 draw calls today and move nothing
  yet; join them into `Solid` if the state is never wired.
- `Glow_<game>` is a cubby's back as a lit panel; `DecorStage` hides all four (`RoomPieces.cubbyGlows`).
- The waiting state as rendered: the panel on, the things pulled out, one warm point light in that cubby
  (60 lm, radius 0.14 m). The light reads at Home scale only because the cubby backs are dark wood; a
  second warm light in an already warm room did not show (renders in the owner's folder). Not wired
  to game state: that is the games' side.

What moved off the lid:

- The candle's flame and light follow the window seat's own candle jar (`DioramaScene.flameHome`), so
  nothing new stands on a cat spot.
- The fern hangs from the left wall's top beam over the paw picture (`make_room.hanging_fern`, part of
  `Room_furniture.usdz`), its lowest frond 0.53 m up, well above her head on the lid (0.40). It
  blocks that stretch of wall for wall pieces (`DecorRoom.home.leftWallBlocked`). Cost: `Room_furniture`
  38,004 to 44,940 triangles; with the cabinet's saving the room is 3,400 triangles heavier.

## The cat on the lid

`DecorLayout.cabinetLid` (`DecorInterface/DecorCabinet.swift`), tested on the pc (`DecorCabinetTests`):

- **Landing**: 1.5 cm from the lid's middle towards the cubbies (`CabinetLid.landing`), her origin at
  the floor's top + the catalog height (0.203) + 0.009. Landing in the middle, nose first, her head
  reached 3 mm into the left wall (seen in the body-point frames); every rest body still fits.
- **Facing**: along the lid's long side, towards the room's front (+z), turned with the piece. Every
  rest body fits that way (sit 0.106 x 0.159, loaf 0.191 x 0.166, sleep 0.132 x 0.133 m, from the
  splats' bounds, 1 cm overhang allowed); facing the camera the loaf hangs 2 cm over each side.
  `CabinetLid.bodiesThatFit` keeps that table honest.
- **Takeoff**: `DecorLayout.takeoff` near the stop in front of the cubbies (`CabinetLid.stop`): the
  floor spot from which the jump up and back down keeps her whole body clear. In the room as it comes
  that is (-0.05, 0.35), 0.34 m out: nearer spots clip the cabinet's front edge with her hind legs on
  `CatWalker.jump`'s arc, which is pinned (`nooki-cat.sha256`) and not changed here.
- **Refusing**: no clear takeoff, or her standing body on the lid inside anything else or a wall: no
  visit, and `.cabinet` joins `noStop`. A chair in front of the cubbies refuses it, and so did most of the
  turned placements tried.
- **Brain**: `RoomAffordance.Kind.cabinet` and `NookiSpot.cabinet`, a nap spot (weight 1 + bold) and a
  bed for resting, so she sits, loafs or sleeps there by her own choice. No tap sends her: taps on the
  cabinet belong to the games. Her body stays above the lid, clear of the cubbies' fronts; that a tap
  on a cubby still reaches the cabinet with her on top is not yet checked in the app.
- **Merging**: `FurnitureMerge` leaves hidden parts alone (the four `Glow_` panels), or they would
  show in the merged copy and could not be lit one by one.
- **Cost**: `cabinetLid` is 18 ms in release on the pc (the sill's takeoff is 24 ms), run once per
  `arrange`, not per frame.

Checked against the real models with `tools/seat-sweep` (pc only: Swift writes the body points, Blender
tests them against `Room_furniture.usdz` and every `Base_*.usdz`):

| Jump | Deepest beyond its ends | Deepest at all |
| --- | --- | --- |
| Up onto the lid | 0 (rug 0.0 mm) | rug 1.0 mm (paws on the rug) |
| Down from the lid | rug 1.1 mm | rug 1.1 mm |
| Standing on the lid | clear of every model | |
| Up onto the window seat (for comparison) | fixtures 1.3 mm, rug 3.7 mm | window seat 5.9 mm (cushion) |

The window seat's board ends at z 0.21 and the lid starts at 0.215: the takeoff in front of the cubbies
never brings her near the board.

## Using the same steps for another seat

1. Model it with its real top and footprint; put its height in `tools/decor-lod/catalog.py`.
2. Plan it as `cabinetLid` does: landing point, facing chosen so every rest body fits, takeoff by
   `takeoff`, refusal when the takeoff or the standing body is not clear.
3. Add its jumps to `tools/seat-sweep/Sources/seat-sweep/main.swift` and run `check_sweep.py`.
4. A seat open beneath (the window seat, a tunnel) needs `CatHop.parts`, or `takeoff` treats it as a
   box from the floor and refuses ways that are really clear.

Time spent: about half a day for the model, the renders and the lid plan; the cat-motion movies were
not made because the Mac was short of disk; a movie of the checked body points, rendered on the pc,
stands in (`lid-jump.mp4` in the owner's folder).
