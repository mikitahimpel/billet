# item-meshes

The real shape of every piece the cat can meet, for the cat-motion harness, and a check of it against the
footprints and heights the room's rules use.

`tools/cat-motion/Sources/CatMotion/ItemMeshes.swift` gives `itemTriangles(item:placement:)`: the triangles of
a piece standing at a `Placement`, in room metres (the room's pivot, the floor's top at y 0.014, the frame
the cat's splats are drawn in). It reads the model the room draws and places it as `DecorStage` does:

- a shop piece (`assetName`, `Decor_*` or `Item_*`): `fit`'s measure scaled to `size`, its bottom middle at
  the holder (the back middle for a wall piece);
- the Home room's own furniture (`Base_*.usdz`, from `apps/ios/Tools/make_room.py`): as modelled, round its
  home cell;
- the holder at the cell's middle, 0.014 up, turned by the placement's angle; on a wall, at the wall's face.

`itemTriangles(item:placement:in:)` adds the shift `DecorLayout.flushShift` draws a piece with against a wall
or a neighbour; the harness's footprints leave it out, so the plain form does too. `roomFixtureTriangles()`
is what never moves (`Room_furniture.usdz`: the round window, the shelf, the picture, the wire). Models
are read once and kept, so a call only turns and moves the triangles.

The Bedroom's own furniture has no model file: the app builds it (`BedroomFurniture.build`). The
`BedroomPieces` library here compiles those builder files as they are (links in `Sources/BedroomPieces/App`,
with a `UIKit` that is AppKit and the few names they take from the rest of the app). Set
`ItemMeshes.build = bedroomPiece` to read them; without it such a piece throws `noModel`.

```sh
tools/item-meshes/check.sh [item ...]   # under the build lock; every piece without names
```

It prints each model's triangles and load time, every piece whose model disagrees with its footprint (turned
0, 1 and 2 eighths), height or floor by more than 1 cm, where `catSpots` seats her on a seat or crate (0.9
of its height, 0.6 for a crate) against the model under her standing outline, and the models that are
open shells (edges with one face), where ray parity cannot tell inside from outside. It fails only when a
model is missing or a shop model does not come out at its catalog size.
