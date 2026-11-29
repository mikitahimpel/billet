"""Builds design options for a games cabinet that stands in the Living room nightstand's place.

Run:
  blender -b --python Tools/make_cabinet.py -- <dir> [cubbies|chest|bench ...]

Writes Base_cabinet-<option>.usdz, made like Tools/make_room.py's pieces: the same shapes, palette and bevels, modelled
in the room's own coordinates at the nightstand's spot (x -0.39, z 0.33, its front facing +x) and moved to the origin
of the nightstand's home cell (-8, 7), so it can stand in for Base_nightstand.usdz as it is.

Every option keeps the nightstand's footprint (0.21 x 0.23 m at the top) and its lid height (y 0.217), and the pillar
candle where DioramaScene.buildCandle draws its flame (-0.41, 0.287, 0.38). Each two-player game has a cubby or a
drawer of its own, with the game's things in it, where its state can show later:
  draw   Draw & guess: a sketchbook and a pencil
  cards  Who knows: a deck of cards, one card standing up
  grid   Sudoku for two: a little tray of tiles
  climb  A way up: stacked blocks
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_room as room  # noqa: E402  (builds nothing: none of its names are asked for)
from make_room import (  # noqa: E402
    BLANKET, CERAMIC, FLOOR, PLUSH, WAX, WOOD, WOOD_DARK, WOOD_LIGHT, kit, mat, rball, rbox, rcone, rcyl, rrod,
)

X, Z = -0.39, 0.33
FRONT = X + 0.095
LID_TOP = 0.217
HOME_CELL = (-8, 7)

INK = 0x4A3A33
PAPER = 0xF6E8D4
RED, SAGE, HONEY, SKY = 0xC0563A, 0x7C9A7E, 0xE3B45C, 0x6F8FB0


def woods():
    return mat(WOOD, rough=0.6), mat(WOOD_LIGHT, rough=0.6), mat(WOOD_DARK, rough=0.6)


def legs(dark):
    for dx in (-0.08, 0.075):
        for dz in (-0.088, 0.088):
            rcone(0.009, 0.012, 0.03, (X + dx, 0.015 + FLOOR / 2, Z + dz), dark)


def lid(wood, overhang=0.0):
    rbox((0.21 + overhang, 0.02, 0.23 + overhang), (X, LID_TOP - 0.01, Z), wood, bevel=0.007)


def candle():
    """The nightstand's pillar candle on its saucer, where the app draws the flame."""
    x, z = X - 0.02, Z + 0.05
    rcyl(0.03, 0.006, (x, 0.22, z), mat(CERAMIC, rough=0.35), bevel=0.003)
    rcyl(0.021, 0.05, (x, 0.248, z), mat(WAX, rough=0.55), bevel=0.006)
    rrod((x, 0.27, z), (x, 0.279, z), 0.0012, mat(0x2E241F))


def knob(y, z, dark):
    rball(0.009, (FRONT + 0.012, y, z), dark, scale=(0.7, 1, 1), detail=(16, 8))


# ---------------------------------------------------------------- what each game keeps
#
# Each takes an opening: `front` (x of its open face), `floor` (y it stands on), `lane` (z of its middle), and the
# opening's `width` (z) and `height` (y). Things stand at the front and face +x, the way the camera sees the piece.


def sketchbook(front, floor, lane, width, height):
    """Draw & guess: a sketchbook facing out, a page showing, a pencil lying in front of it."""
    w, h = width * 0.72, height * 0.82
    x = front - 0.026
    rbox((0.012, h, w), (x, floor + h / 2, lane), mat(RED, rough=0.7), bevel=0.003)
    rbox((0.004, h * 0.62, w * 0.62), (x + 0.007, floor + h * 0.52, lane), mat(PAPER, rough=0.9), bevel=0.0015)
    rrod((x + 0.0095, floor + h * 0.4, lane - w * 0.18), (x + 0.0095, floor + h * 0.62, lane + w * 0.16), 0.0018,
         mat(INK, rough=0.7))
    y = floor + 0.0045
    rrod((front - 0.012, y, lane - w * 0.45), (front - 0.006, y, lane + w * 0.3), 0.0045, mat(HONEY, rough=0.6))
    rcone(0.0045, 0.0008, 0.011, (front - 0.0055, y, lane + w * 0.3 + 0.0055), mat(0xF3E2C0, rough=0.6),
          bevel=0).rotation_euler = (math.pi / 2, 0, 0)


def deck(front, floor, lane, width, height):
    """Who knows: a card standing up facing out, a little stack lying in front of it."""
    w, h = width * 0.6, height * 0.78
    x = front - 0.03
    rbox((0.005, h, w), (x, floor + h / 2, lane), mat(SKY, rough=0.7), bevel=0.0025)
    rbox((0.002, h * 0.72, w * 0.7), (x + 0.003, floor + h / 2, lane), mat(PAPER, rough=0.8), bevel=0.001)
    rball(min(w, h) * 0.14, (x + 0.004, floor + h * 0.52, lane), mat(RED, rough=0.7), scale=(0.35, 1, 1),
          detail=(16, 8))
    for k, tone in enumerate((PAPER, SKY, PAPER, SKY)):
        rbox((0.034, 0.004, w * 0.8), (front - 0.008, floor + 0.002 + k * 0.004, lane + (k % 2) * 0.002),
             mat(tone, rough=0.7), bevel=0.0015)


def tiles(front, floor, lane, width, height):
    """Sudoku for two: a tray of nine tiles standing up facing out, two of them coloured in."""
    size = min(width, height) * 0.82
    x = front - 0.02
    rbox((0.008, size, size), (x, floor + size / 2, lane), mat(WOOD_LIGHT, rough=0.6), bevel=0.003)
    step = size / 3.3
    for i in range(3):
        for j in range(3):
            tone = SAGE if (i, j) == (0, 2) else HONEY if (i, j) == (1, 1) else PAPER
            rbox((0.004, step * 0.8, step * 0.8), (x + 0.005, floor + size / 2 + (i - 1) * step, lane + (j - 1) * step),
                 mat(tone, rough=0.7), bevel=0.0015)


def blocks(front, floor, lane, width, height):
    """A way up: three rounded blocks stacked a little off true."""
    s = min(width * 0.5, height * 0.31)
    x = front - 0.03
    for k, (tone, dx, dz, yaw) in enumerate(((SAGE, 0.0, -0.004, 0.0), (HONEY, 0.004, 0.004, 0.3),
                                              (RED, -0.002, -0.002, -0.2))):
        rbox((s, s * 0.92, s), (x + dx, floor + s * 0.46 + k * s * 0.92, lane + dz), mat(tone, rough=0.7),
             bevel=s * 0.2, yaw=yaw)


GAMES = [sketchbook, deck, tiles, blocks]


# ---------------------------------------------------------------- the options


def case(wood, light, y0, y1, back_x):
    """The open case: two sides, a bottom board and a back, all rounded; returns the opening's floor."""
    mid_y = (y0 + y1) / 2
    for dz in (-0.094, 0.094):
        rbox((0.19, y1 - y0, 0.022), (X - 0.005, mid_y, Z + dz), wood, bevel=0.01)
    rbox((0.19, 0.022, 0.21), (X - 0.005, y0 + 0.011, Z), wood, bevel=0.01)
    rbox((0.02, y1 - y0, 0.2), (back_x, mid_y, Z), light, bevel=0.004)
    return y0 + 0.022


def cubbies():
    """A 2 x 2 cubby case: an open, rounded box for each game, its things at the front."""
    wood, light, dark = woods()
    legs(dark)
    lid(wood)
    y0, y1 = 0.03, 0.197
    bottom = case(wood, light, y0, y1, X - 0.03)
    shelf_y, shelf = 0.118, 0.016
    rbox((0.15, shelf, 0.19), (X + 0.012, shelf_y, Z), wood, bevel=0.007)
    rbox((0.15, y1 - bottom, 0.016), (X + 0.012, (y1 + bottom) / 2, Z), wood, bevel=0.007)
    inner = 0.083 - 0.008
    rows = ((bottom, shelf_y - shelf / 2 - bottom), (shelf_y + shelf / 2, y1 - shelf_y - shelf / 2))
    lanes = (Z - 0.0455, Z + 0.0455)
    k = 0
    for floor, height in reversed(rows):
        for lane in lanes:
            GAMES[k](FRONT, floor, lane, inner, height)
            k += 1
    candle()


def chest():
    """A chest of four drawers, two up and two down, each a game's; the top front one stands open."""
    wood, light, dark = woods()
    legs(dark)
    lid(wood)
    rbox((0.19, 0.17, 0.21), (X - 0.005, 0.112, Z), wood, bevel=0.01)
    rows = (0.15, 0.07)
    lanes = (Z - 0.048, Z + 0.048)
    tabs = [RED, SKY, SAGE, HONEY]
    k = 0
    for y in rows:
        for lane in lanes:
            pull = 0.055 if k == 1 else 0.0
            rbox((0.012, 0.068, 0.088), (FRONT + pull, y, lane), light, bevel=0.006)
            knob(y + 0.01, lane, dark)
            # A coloured tab under the knob says whose game it is, the way a card file is labelled.
            rbox((0.004, 0.012, 0.032), (FRONT + pull + 0.007, y - 0.016, lane), mat(tabs[k], rough=0.7),
                 bevel=0.002)
            if pull:
                # The open drawer: low sides and a floor behind its front, the game lying in it to be seen from above.
                depth, side = 0.07, 0.03
                cx = FRONT + pull - depth / 2
                rbox((depth, 0.007, 0.08), (cx, y - 0.026, lane), light, bevel=0.003)
                for dz in (-0.037, 0.037):
                    rbox((depth, side, 0.006), (cx, y - 0.03 + side / 2, lane + dz), light, bevel=0.0025)
                deck(FRONT + pull - 0.01, y - 0.022, lane, 0.07, 0.05)
            k += 1
    candle()


def bench():
    """A low case with three tall open slots under a plump cushion lid: three of the games stand in them like books."""
    wood, light, dark = woods()
    legs(dark)
    y0, y1 = 0.03, 0.197
    bottom = case(wood, light, y0, y1, X - 0.03)
    lid(wood)
    for dz in (-0.031, 0.031):
        rbox((0.15, y1 - bottom, 0.014), (X + 0.012, (y1 + bottom) / 2, Z + dz), wood, bevel=0.006)
    height = y1 - bottom
    for lane, width, game in ((Z - 0.058, 0.04, sketchbook), (Z, 0.048, tiles), (Z + 0.058, 0.04, deck)):
        game(FRONT, bottom, lane, width, height)
    # The cushion, piped like the window seat's, beside the candle's corner.
    cushion = mat(BLANKET, rough=1, sheen=0.6)
    rbox((0.18, 0.026, 0.13), (X - 0.004, LID_TOP + 0.011, Z - 0.042), cushion, bevel=0.012)
    for dz in (-0.075, -0.01):
        rball(0.006, (X - 0.004, LID_TOP + 0.024, Z + dz), mat(0xC8633F, rough=0.7), scale=(1, 0.5, 1),
              detail=(12, 6))
    candle()


OPTIONS = {"cubbies": cubbies, "chest": chest, "bench": bench}

for name, build in OPTIONS.items():
    if room.ONLY and name not in room.ONLY:
        continue
    room.bpy.ops.wm.read_factory_settings(use_empty=True)
    kit._materials.clear()
    build()
    room.join_solid()
    room.move_origin(*HOME_CELL)
    kit.export_usdz(os.path.join(room.OUT_DIR, f"Base_cabinet-{name}.usdz"))
    print("CABINET", name)
