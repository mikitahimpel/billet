"""Builds the games cabinet: a 2 x 2 cubby case that stands in the Living room nightstand's place.

Run:
  blender -b --python Tools/make_cabinet.py -- <dir> [waiting=<game> ...]

Writes Base_cabinet.usdz, made like Tools/make_room.py's pieces: the same shapes, palette and bevels, modelled in the
room's own coordinates at the nightstand's spot (x -0.39, z 0.33, its front facing +x) and moved to the origin of the
nightstand's home cell (-8, 7), so it stands in for Base_nightstand.usdz as it is. It keeps the nightstand's footprint
(0.21 x 0.23 m at the lid) and lid height (y 0.217); the lid is left bare, for the cat.

Each two-player game has a cubby, its things standing at the front, facing the room:
  draw   Draw & guess: a sketchbook with a page showing, a pencil
  cards  Who knows: a card standing up, a little stack
  grid   Sudoku for two: a tray of tiles
  climb  A way up: stacked blocks

Nodes the app moves or lights stay out of the joined `Solid`:
  Prop_<game>  the game's things, which slide out of the cubby by WAITING_PULL while the game waits on the player;
  Glow_<game>  the cubby's back as a warm lit panel, shown only while the game waits (DioramaScene.glows makes it
               emissive, as it does the lamp's shade).

`idle` also writes Base_cabinet-idle.usdz with no glow, and `waiting=<game>` writes Base_cabinet-<game>.usdz with that cubby in its waiting state and the other glows left
out, to render the state as the app would draw it.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_room as room  # noqa: E402  (builds nothing: none of its names are asked for)
from make_room import (  # noqa: E402
    FLOOR, PLUSH, WOOD, WOOD_DARK, WOOD_LIGHT, bpy, kit, mat, named, rball, rbox, rcone, rrod,
)

X, Z = -0.39, 0.33
FRONT = X + 0.095
LID_TOP = 0.217
HOME_CELL = (-8, 7)
# How far a waiting game's things come out past the cubby's front: about half a cubby, which reads as something
# sticking out at the Home room's framing (a cubby is ~35 px wide there on a 3x phone).
WAITING_PULL = 0.035

INK = 0x4A3A33
PAPER = 0xF6E8D4
RED, SAGE, HONEY, SKY = 0xC0563A, 0x7C9A7E, 0xE3B45C, 0x6F8FB0
# The lamp shade's warm white (make_room.stool_lamp's Glow_lamp).
GLOW = 0xFFE2AE


def woods():
    return mat(WOOD, rough=0.6), mat(WOOD_LIGHT, rough=0.6), mat(WOOD_DARK, rough=0.6)


# ---------------------------------------------------------------- what each game keeps
#
# Each takes an opening: `front` (x of its open face), `floor` (y it stands on), `lane` (z of its middle), and the
# opening's `width` (z) and `height` (y). Things stand at the front and face +x, the way the camera sees the piece.


def sketchbook(front, floor, lane, width, height):
    """Draw & guess: a sketchbook facing out, a page with a scribble on it, a pencil lying in front."""
    w, h = width * 0.66, height * 0.74
    x = front - 0.02
    rbox((0.012, h, w), (x, floor + h / 2, lane), mat(RED, rough=0.7), bevel=0.003)
    rbox((0.004, h * 0.66, w * 0.68), (x + 0.007, floor + h * 0.53, lane), mat(PAPER, rough=0.9), bevel=0.0015)
    rrod((x + 0.0095, floor + h * 0.38, lane - w * 0.2), (x + 0.0095, floor + h * 0.66, lane + w * 0.18), 0.0022,
         mat(INK, rough=0.7))
    y = floor + 0.005
    tip_z = lane + w * 0.3
    rrod((front - 0.006, y, lane - w * 0.45), (front - 0.006, y, tip_z), 0.005, mat(HONEY, rough=0.6))
    rcone(0.005, 0.0008, 0.012, (front - 0.006, y, tip_z + 0.006), mat(0xF3E2C0, rough=0.6),
          bevel=0).rotation_euler = (1.5708, 0, 0)


def deck(front, floor, lane, width, height):
    """Who knows: a card standing up facing out, a little stack lying in front of it."""
    w, h = width * 0.56, height * 0.74
    x = front - 0.024
    rbox((0.005, h, w), (x, floor + h / 2, lane), mat(SKY, rough=0.7), bevel=0.0025)
    rbox((0.002, h * 0.74, w * 0.72), (x + 0.003, floor + h / 2, lane), mat(PAPER, rough=0.8), bevel=0.001)
    rball(min(w, h) * 0.17, (x + 0.004, floor + h * 0.52, lane), mat(RED, rough=0.7), scale=(0.35, 1, 1),
          detail=(16, 8))
    for k, tone in enumerate((PAPER, SKY, PAPER, SKY)):
        rbox((0.034, 0.004, w * 0.86), (front - 0.008, floor + 0.002 + k * 0.004, lane + (k % 2) * 0.002),
             mat(tone, rough=0.7), bevel=0.0015)


def tiles(front, floor, lane, width, height):
    """Sudoku for two: a tray of nine tiles standing up facing out, two of them coloured in."""
    size = min(width, height) * 0.76
    x = front - 0.016
    rbox((0.008, size, size), (x, floor + size / 2, lane), mat(WOOD_LIGHT, rough=0.6), bevel=0.003)
    step = size / 3.3
    for i in range(3):
        for j in range(3):
            tone = SAGE if (i, j) == (0, 2) else HONEY if (i, j) == (1, 1) else PAPER
            rbox((0.004, step * 0.8, step * 0.8), (x + 0.005, floor + size / 2 + (i - 1) * step, lane + (j - 1) * step),
                 mat(tone, rough=0.7), bevel=0.0015)


def blocks(front, floor, lane, width, height):
    """A way up: three rounded blocks stacked a little off true."""
    s = min(width * 0.52, height * 0.32)
    x = front - 0.024
    for k, (tone, dx, dz, yaw) in enumerate(((SAGE, 0.0, -0.004, 0.0), (HONEY, 0.004, 0.004, 0.3),
                                              (RED, -0.002, -0.002, -0.2))):
        rbox((s, s * 0.92, s), (x + dx, floor + s * 0.46 + k * s * 0.92, lane + dz), mat(tone, rough=0.7),
             bevel=s * 0.2, yaw=yaw)


# Top row first, each row from the back of the room (-z) to the front.
GAMES = [("draw", sketchbook), ("cards", deck), ("grid", tiles), ("climb", blocks)]


# ---------------------------------------------------------------- the case


Y0, Y1 = 0.03, 0.197
SHELF_Y, SHELF = 0.118, 0.016
BACK_X = X - 0.03
LANES = (Z - 0.0455, Z + 0.0455)
INNER = 0.083 - 0.008


def legs(dark):
    for dx in (-0.08, 0.075):
        for dz in (-0.088, 0.088):
            rcone(0.009, 0.012, 0.03, (X + dx, 0.015 + FLOOR / 2, Z + dz), dark)


def case():
    """Lid, sides, bottom board, back, the shelf and the divider, all rounded."""
    wood, _, dark = woods()
    legs(dark)
    rbox((0.21, 0.02, 0.23), (X, LID_TOP - 0.01, Z), wood, bevel=0.007)
    mid_y = (Y0 + Y1) / 2
    for dz in (-0.094, 0.094):
        rbox((0.19, Y1 - Y0, 0.022), (X - 0.005, mid_y, Z + dz), wood, bevel=0.01)
    rbox((0.19, 0.022, 0.21), (X - 0.005, Y0 + 0.011, Z), wood, bevel=0.01)
    # The cubbies' back in the dark wood, so a lit one stands out of the others.
    rbox((0.02, Y1 - Y0, 0.2), (BACK_X, mid_y, Z), dark, bevel=0.004)
    bottom = Y0 + 0.022
    rbox((0.15, SHELF, 0.19), (X + 0.012, SHELF_Y, Z), wood, bevel=0.007)
    rbox((0.15, Y1 - bottom, 0.016), (X + 0.012, (Y1 + bottom) / 2, Z), wood, bevel=0.007)


def openings():
    """(floor, height, lane) of each cubby, in GAMES' order."""
    bottom = Y0 + 0.022
    rows = ((SHELF_Y + SHELF / 2, Y1 - SHELF_Y - SHELF / 2), (bottom, SHELF_Y - SHELF / 2 - bottom))
    return [(floor, height, lane) for floor, height in rows for lane in LANES]


def glow_panel(game, floor, height, lane):
    """The cubby's back as a lit panel, just proud of the case's back."""
    panel = rbox((0.004, height - 0.008, INNER - 0.008), (BACK_X + 0.0125, floor + height / 2, lane), mat(GLOW),
                 bevel=0.003)
    return named(panel, f"Glow_{game}")


def join(objects, name):
    """Applies the modifiers of `objects` and joins them into one mesh named `name`."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    return named(bpy.context.object, name)


def build(waiting=None, glows=True):
    """The cabinet; `waiting` pulls that game's things out, and `glows` keeps every cubby's panel or only its."""
    case()
    join(list(bpy.context.scene.objects), "Solid")
    for (game, things), (floor, height, lane) in zip(GAMES, openings()):
        before = set(bpy.context.scene.objects)
        pull = WAITING_PULL if game == waiting else 0.0
        things(FRONT + pull, floor, lane, INNER, height)
        join([o for o in bpy.context.scene.objects if o not in before], f"Prop_{game}")
        if glows or game == waiting:
            glow_panel(game, floor, height, lane)


def write(path, **state):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit._materials.clear()
    build(**state)
    room.move_origin(*HOME_CELL)
    kit.export_usdz(path)
    print("CABINET", path)


write(os.path.join(room.OUT_DIR, "Base_cabinet.usdz"))
for arg in room.ONLY:
    if arg == "idle":
        write(os.path.join(room.OUT_DIR, "Base_cabinet-idle.usdz"), glows=False)
    elif arg.startswith("waiting="):
        game = arg.split("=", 1)[1]
        write(os.path.join(room.OUT_DIR, f"Base_cabinet-{game}.usdz"), waiting=game, glows=False)
